module Failure = Engine_run.Failure
module Choices = Sv_actions.New_game_choices

type screen = {
  home : bool;
  language_row : int option;
  label_row : int option;
  look_picker : bool;
  look : int option;
  keyboard_cursor : Switch.Code_keyboard.key option;
  text_pixels : int;
  ready_row : int option;
}

let nothing =
  {
    home = false;
    language_row = None;
    label_row = None;
    look_picker = false;
    look = None;
    keyboard_cursor = None;
    text_pixels = 0;
    ready_row = None;
  }

type game_steps = {
  read_screen : unit -> screen;
  submit : Wire.command list -> unit;
  launch : unit -> (unit, string) result;
  now : unit -> float;
  log : string -> unit;
}

let ( let* ) = Result.bind

let by_hand_hint =
  "To play the choices by hand, stop the run and pick them on the console."

let refused message =
  Failure.cause ~repeats:true "new_game_refused" (message ^ " " ^ by_hand_hint)

let failed message =
  Failure.cause "new_game_failed"
    ("SV new game: " ^ message ^ " " ^ by_hand_hint)

let log steps line = steps.log ("SV new game: " ^ line)
let wait steps ms = steps.submit [ Wire.Wait { wait_ms = ms } ]
let poll_ms = 250
let press_hold_ms = 80
let choice_release_ms = 500

let press steps button release_ms =
  steps.submit
    [ Wire.press ~hold_ms:press_hold_ms ~cooldown_ms:release_ms [ button ] ]

let wait_for steps ~timeout_ms check =
  let deadline = steps.now () +. float_of_int timeout_ms in
  let rec go () =
    if check (steps.read_screen ()) then true
    else if steps.now () >= deadline then false
    else (
      wait steps poll_ms;
      go ())
  in
  go ()

let home_wait_ms = 2000
let wake_release_ms = 1000

let not_on_home =
  refused
    "00.00-new-game starts a new game (no save) from the Switch HOME. It is \
     not on screen; pressed B once to wake the screen, nothing else was \
     pressed."

let on_home s = s.home

let wake_home steps =
  log steps "HOME not detected; pressing B once to wake a dimmed screen.";
  press steps Wire.B wake_release_ms;
  if wait_for steps ~timeout_ms:home_wait_ms on_home then Ok ()
  else Error not_on_home

let require_home steps =
  if wait_for steps ~timeout_ms:home_wait_ms on_home then Ok ()
  else wake_home steps

let launch steps =
  let* () = require_home steps in
  log steps "starting on the Switch HOME.";
  Result.map_error
    (fun e -> failed ("the launch from HOME failed: " ^ e))
    (steps.launch ())

let launch_limit_ms = 60_000

let wait_for_language_list steps =
  if
    wait_for steps ~timeout_ms:launch_limit_ms (fun s ->
        Option.is_some s.language_row)
  then (
    log steps "the language list shows.";
    Ok ())
  else
    Error (failed "the language list did not show within 60 s of the launch.")

let language_tries = 24
let language_tap_release_ms = 600
let last_row = Sv_readers.Language_list.rows - 1

let language_not_reached tag =
  Error
    (failed
       (Printf.sprintf "the language list's highlight did not reach %s." tag))

(* [seen]: the row the label last read on, never the highlighted one. *)
let rec pick_language steps tag ~seen attempt =
  let tap b =
    press steps b language_tap_release_ms;
    pick_language steps tag ~seen (attempt + 1)
  in
  if attempt >= language_tries then language_not_reached tag
  else
    let s = steps.read_screen () in
    match (s.language_row, s.label_row, seen) with
    | None, _, _ ->
        wait steps poll_ms;
        pick_language steps tag ~seen (attempt + 1)
    | Some h, Some row, _ when row <> h ->
        let seen = Some row in
        press steps
          (if row > h then Wire.Down else Wire.Up)
          language_tap_release_ms;
        pick_language steps tag ~seen (attempt + 1)
    | Some h, None, Some row when row = h ->
        log steps (Printf.sprintf "language %s (row %d): A." tag h);
        press steps Wire.A choice_release_ms;
        Ok ()
    | Some h, None, Some row -> tap (if row > h then Wire.Down else Wire.Up)
    | Some h, _, _ -> tap (if h = last_row then Wire.Up else Wire.Down)

let look_columns = 4
let look_cell look = ((look - 1) mod look_columns, (look - 1) / look_columns)

(* Column first, then row. *)
let first_move ~from:(c0, r0) ~to_:(c1, r1) =
  if c1 > c0 then Some (1., 0.)
  else if c1 < c0 then Some (-1., 0.)
  else if r1 > r0 then Some (0., -1.)
  else if r1 < r0 then Some (0., 1.)
  else None

let tilt steps (x, y) =
  match Wire.stick x y with
  | Ok s ->
      let hold_ms = 150 and cooldown_ms = 500 in
      steps.submit [ Wire.press ~left_stick:s ~hold_ms ~cooldown_ms [] ]
  | Error _ -> ()

let read_settled_look steps =
  let settled_reads = 14 and settled_gap_ms = 150 in
  let rec go previous n =
    if n >= settled_reads then None
    else
      let look = (steps.read_screen ()).look in
      if look <> None && look = previous then look
      else (
        wait steps settled_gap_ms;
        go look (n + 1))
  in
  go None 0

let look_not_read look =
  Error
    (failed
       (Printf.sprintf "the look picker's highlight was not read on look %d."
          look))

let look_picked steps look =
  log steps (Printf.sprintf "look %d: A." look);
  press steps Wire.A choice_release_ms;
  Ok ()

let rec tilt_to_look steps look ~unread attempt =
  let look_tries = 24 and max_unread = 6 in
  if attempt >= look_tries || unread > max_unread then look_not_read look
  else
    match read_settled_look steps with
    | None ->
        tilt steps (-1., 0.);
        tilt_to_look steps look ~unread:(unread + 1) (attempt + 1)
    | Some l when l = look -> look_picked steps look
    | Some l -> tilt_from steps look ~from:l ~unread attempt

and tilt_from steps look ~from ~unread attempt =
  match first_move ~from:(look_cell from) ~to_:(look_cell look) with
  | None -> look_not_read look
  | Some d ->
      tilt steps d;
      tilt_to_look steps look ~unread (attempt + 1)

let pick_look steps look =
  let picker_wait_ms = 20_000 in
  if not (wait_for steps ~timeout_ms:picker_wait_ms (fun s -> s.look_picker))
  then
    Error
      (failed "the look picker did not show within 20 s of the language's A.")
  else tilt_to_look steps look ~unread:0 0

let typing_steps steps : Switch.Keyboard_typing.game_steps =
  {
    read_cursor = (fun () -> (steps.read_screen ()).keyboard_cursor);
    read_text_pixels = (fun () -> (steps.read_screen ()).text_pixels);
    submit = steps.submit;
    log = steps.log;
  }

let type_name steps name =
  let keyboard_wait_ms = 20_000 and keyboard_settle_ms = 1000 in
  if
    not
      (wait_for steps ~timeout_ms:keyboard_wait_ms (fun s ->
           Option.is_some s.keyboard_cursor))
  then
    Error (failed "the name keyboard did not show within 20 s of the look's A.")
  else (
    wait steps keyboard_settle_ms;
    log steps (Printf.sprintf "typing \"%s\"." name);
    Result.map_error failed
      (Switch.Keyboard_typing.type_text (typing_steps steps) name))

let on_ready s = Option.is_some s.ready_row
let submit_presses = 3

let rec submit_name steps pressed =
  let submit_wait_ms = 5000 in
  if pressed > submit_presses then
    Error (failed "the ready screen did not show after the name's +.")
  else (
    log steps (Printf.sprintf "keyboard: + (%d of at most 3)." pressed);
    press steps Wire.Plus choice_release_ms;
    next_plus steps pressed (wait_for steps ~timeout_ms:submit_wait_ms on_ready))

and next_plus steps pressed ready =
  if ready then Ok () else submit_name steps (pressed + 1)

let rec confirm_ready steps attempt =
  let ready_tries = 3 and gone_wait_ms = 10_000 in
  match (steps.read_screen ()).ready_row with
  | Some 0 ->
      log steps "Ready!: A.";
      press steps Wire.A choice_release_ms;
      if wait_for steps ~timeout_ms:gone_wait_ms (fun s -> not (on_ready s))
      then (
        log steps "the opening movie starts.";
        Ok ())
      else Error (failed "the ready screen stayed after Ready!'s A.")
  | Some _ when attempt < ready_tries ->
      press steps Wire.Up choice_release_ms;
      confirm_ready steps (attempt + 1)
  | _ -> Error (failed "Ready! was not read highlighted on the ready screen.")

let run steps (c : Choices.t) =
  match Choices.problem c with
  | Some p -> Error (refused p)
  | None ->
      log steps ("choices: " ^ Choices.describe c ^ ".");
      let* () = launch steps in
      let* () = wait_for_language_list steps in
      let* () = pick_language steps c.language ~seen:None 0 in
      let* () = pick_look steps c.look in
      let* () = type_name steps c.name in
      let* () = submit_name steps 1 in
      confirm_ready steps 0

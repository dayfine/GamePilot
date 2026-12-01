module Failure = Engine_run.Failure
module Input = Story_input

type screen = {
  main_menu : int option;
  menu_lit : bool;
  yes_no : Sv_readers.Yes_no.t;
  dialog : Sv_readers.Dialog_box.t;
  overworld : bool;
  map : bool;
  bearing : float option;
  tutorial : bool;
}

let nothing =
  {
    main_menu = None;
    menu_lit = false;
    yes_no = Not_shown;
    dialog = No_dialog;
    overworld = false;
    map = false;
    bearing = None;
    tutorial = false;
  }

type game_steps = {
  read_screen : unit -> screen;
  submit : Wire.command list -> unit;
  now : unit -> float;
  log : string -> unit;
}

type starter = Sprigatito | Fuecoco | Quaxly

let ( let* ) = Result.bind

let failed kind message =
  Failure.cause kind
    ("SV starter: " ^ message
   ^ " Reload the save made at the checkpoint's start and run it again.")

let log steps line = steps.log ("SV starter: " ^ line)
let press steps = Input.press steps.submit

let wait_for steps ~timeout_ms check =
  Input.wait_for ~submit:steps.submit ~now:steps.now ~read:steps.read_screen
    ~timeout_ms check

let save_steps steps : Tutorial_save.game_steps =
  {
    read_screen =
      (fun () ->
        let s = steps.read_screen () in
        {
          menu_open = s.main_menu <> None || s.menu_lit;
          yes_no = s.yes_no;
          dialog = s.dialog;
        });
    submit = steps.submit;
    now = steps.now;
    log = steps.log;
  }

(* Back to the overworld: [gap_ms] first, then B every [gap_ms], at most 10,
   until the overworld. *)
let b_presses = 10

let back_to_overworld steps ~gap_ms =
  let rec go pressed =
    match wait_for steps ~timeout_ms:gap_ms (fun s -> s.overworld) with
    | Some _ -> Ok ()
    | None when pressed >= b_presses ->
        Error (failed "overworld_failed" "no overworld after 10 presses of B.")
    | None ->
        press steps Wire.B;
        go (pressed + 1)
  in
  go 0

(* The minimap unlocked: the map opened (Y), the right stick's click twice, B,
   then back to the overworld with 7 s between presses. *)
let map_wait_ms = 10_000
let click = { Input.hold = 160; release = 160 }
let unlock_gap_ms = 7000

let unlock_minimap steps () =
  press steps Wire.Y;
  match wait_for steps ~timeout_ms:map_wait_ms (fun s -> s.map) with
  | None -> Error (failed "map_failed" "the map did not open after Y.")
  | Some _ ->
      Input.press_with click steps.submit Wire.RStick;
      Input.press_with click steps.submit Wire.RStick;
      Input.press_with { hold = 160; release = 800 } steps.submit Wire.B;
      back_to_overworld steps ~gap_ms:unlock_gap_ms

let turn_steps steps : Camera_turn.game_steps =
  {
    read_bearing = (fun () -> (steps.read_screen ()).bearing);
    submit = steps.submit;
    unlock_minimap = unlock_minimap steps;
    log = steps.log;
  }

let nemona_bearing = 4.62

(* The fork's road walk: up 28.8 s, then left 240 ms, each 400 ms released. *)
type tilt = { x : float; y : float; ms : int }

let road = [ { x = 0.; y = 1.; ms = 28_800 }; { x = -1.; y = 0.; ms = 240 } ]
let tilt_release_ms = 400

let walk_road steps =
  List.iter
    (fun t ->
      Input.stick_with steps.submit (t.x, t.y) ~hold_ms:t.ms
        ~release_ms:tilt_release_ms)
    road

(* Forward until a dialog box shows, 20 s at most. *)
let walk_step_ms = 500
let door_limit_ms = 20_000

let walk_until_dialog steps =
  let deadline = steps.now () +. float_of_int door_limit_ms in
  let rec go () =
    if (steps.read_screen ()).dialog <> No_dialog then Ok ()
    else if steps.now () >= deadline then
      Error
        (failed "walk_failed" "no dialog box within 20 s of walking forward.")
    else (
      Input.stick steps.submit (0., 1.) walk_step_ms;
      go ())
  in
  go ()

(* A mashed until the overworld, 360 s at most, read every 2 s of mashing. *)
let mash_chunk_ms = 2000
let mash_limit_ms = 360_000

let mash_until_overworld steps =
  let deadline = steps.now () +. float_of_int mash_limit_ms in
  let rec go () =
    if (steps.read_screen ()).overworld then Ok ()
    else if steps.now () >= deadline then
      Error
        (failed "overworld_failed" "no overworld within 360 s of mashing A.")
    else (
      Input.mash steps.submit Wire.A mash_chunk_ms;
      go ())
  in
  go ()

(* The stick toward each starter, 640 ms, then 160 ms released. *)
let starter_tilt = function
  | Sprigatito -> (-0.414, 1.)
  | Fuecoco -> (0.409, 1.)
  | Quaxly -> (0., 1.)

let starter_name = function
  | Sprigatito -> "Sprigatito"
  | Fuecoco -> "Fuecoco"
  | Quaxly -> "Quaxly"

let choose_ms = 640
let choose_release_ms = 160
let dialog_limit_ms = 20_000
let prompt s = s.dialog <> No_dialog && s.yes_no <> Not_shown

(* The dialog cleared, A at each advance arrow, until [stop] reads; 20 s with
   neither: [dialog_failed]. *)
let rec clear_until steps ~what stop =
  match
    wait_for steps ~timeout_ms:dialog_limit_ms (fun s ->
        stop s || s.dialog = Finished)
  with
  | None ->
      Error
        (failed "dialog_failed"
           (Printf.sprintf "no dialog arrow or %s within 20 s." what))
  | Some s when stop s -> Ok ()
  | Some _ ->
      press steps Wire.A;
      clear_until steps ~what stop

(* The overworld counts once it holds [overworld_hold_ms] with no dialog: it
   shows for a moment between two of a scene's dialogs. *)
let overworld_hold_ms = 2000
let in_overworld s = s.overworld && s.dialog = No_dialog

let held steps =
  let until = steps.now () +. float_of_int overworld_hold_ms in
  let rec go () =
    if not (in_overworld (steps.read_screen ())) then false
    else if steps.now () >= until then true
    else (
      Input.wait steps.submit Input.poll_ms;
      go ())
  in
  go ()

let rec clear_to_overworld steps =
  let* () = clear_until steps ~what:"the overworld" in_overworld in
  if held steps then Ok () else clear_to_overworld steps

let nickname_mash_ms = 800

let choose steps starter =
  log steps ("picking " ^ starter_name starter ^ ".");
  let x, y = starter_tilt starter in
  Input.stick_with steps.submit (x, y) ~hold_ms:choose_ms
    ~release_ms:choose_release_ms;
  press steps Wire.A;
  let* () = clear_until steps ~what:"the take-it prompt" prompt in
  press steps Wire.A;
  let* () = clear_until steps ~what:"the nickname prompt" prompt in
  Input.mash steps.submit Wire.B nickname_mash_ms;
  clear_to_overworld steps

(* X every 2 s, at most 10, until the tutorial card; then A at each card until
   none comes for 5 s. *)
let x_gap = { Input.hold = 160; release = 2000 }
let x_presses = 10
let tutorial_quiet_ms = 5000

let rec open_tutorial steps pressed =
  if (steps.read_screen ()).tutorial then Ok ()
  else if pressed >= x_presses then
    Error (failed "tutorial_failed" "no tutorial card after 10 presses of X.")
  else (
    Input.press_with x_gap steps.submit Wire.X;
    open_tutorial steps (pressed + 1))

let rec clear_tutorial steps =
  match wait_for steps ~timeout_ms:tutorial_quiet_ms (fun s -> s.tutorial) with
  | Some _ ->
      press steps Wire.A;
      clear_tutorial steps
  | None -> ()

(* The fork's blind presses in the starter's summary: from the menu's party
   column, A twice (the second 5 s), Right to the moves, Y, A on move 1, Down
   four times (two to spare for dropped presses), A on move 3. *)
type press = { button : Wire.button; timing : Input.press_timing }

let dpad = { Input.hold = 120; release = 320 }
let quick = { Input.hold = 160; release = 320 }

let swap_presses =
  [
    { button = Wire.A; timing = { hold = 160; release = 5000 } };
    { button = Wire.Right; timing = { hold = 120; release = 1000 } };
    { button = Wire.Y; timing = quick };
    { button = Wire.A; timing = quick };
    { button = Wire.Down; timing = dpad };
    { button = Wire.Down; timing = dpad };
    { button = Wire.Down; timing = dpad };
    { button = Wire.Down; timing = dpad };
    { button = Wire.A; timing = quick };
  ]

let menu_wait_ms = 10_000
let party_column = { Input.hold = 120; release = 1000 }
let b_gap_ms = 3000

let open_menu steps =
  press steps Wire.X;
  match
    wait_for steps ~timeout_ms:menu_wait_ms (fun s ->
        s.main_menu <> None || s.menu_lit)
  with
  | Some _ -> Ok ()
  | None -> Error (failed "menu_failed" "the main menu did not open after X.")

let swap_moves steps =
  log steps "swapping the starter's moves 1 and 3.";
  let* () = back_to_overworld steps ~gap_ms:b_gap_ms in
  let* () = open_menu steps in
  Input.press_with party_column steps.submit Wire.Left;
  press steps Wire.A;
  List.iter
    (fun p -> Input.press_with p.timing steps.submit p.button)
    swap_presses;
  back_to_overworld steps ~gap_ms:b_gap_ms

let face steps = Camera_turn.face (turn_steps steps) nemona_bearing

let to_nemona steps =
  let* () = face steps in
  walk_road steps;
  let* () = face steps in
  let* () = walk_until_dialog steps in
  log steps "at Nemona's house.";
  mash_until_overworld steps

let run steps starter =
  let* () = Tutorial_save.run (save_steps steps) in
  let* () = to_nemona steps in
  let* () = choose steps starter in
  log steps "the auto-heal tutorial.";
  let* () = open_tutorial steps 0 in
  clear_tutorial steps;
  let* () = swap_moves steps in
  open_menu steps

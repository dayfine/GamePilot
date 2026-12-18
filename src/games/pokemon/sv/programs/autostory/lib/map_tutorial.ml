module Failure = Engine_run.Failure
module Input = Sv_actions.Story_input
module Dialog = Sv_readers.Dialog_box
module Map = Sv_readers.Map_screen

type screen = {
  main_menu : int option;
  yes_no : Sv_readers.Yes_no.t;
  dialog : Dialog.t;
  overworld : bool;
  white_a : bool;
  map : Map.t;
}

let nothing =
  {
    main_menu = None;
    yes_no = Not_shown;
    dialog = No_dialog;
    overworld = false;
    white_a = false;
    map = Not_shown;
  }

type game_steps = {
  read_screen : unit -> screen;
  submit : Input.submit;
  race : Wire.command list -> stop:(screen -> bool) -> bool;
  now : unit -> float;
  log : string -> unit;
}

let ( let* ) = Result.bind

let failed kind message =
  Failure.cause kind
    ("SV map tutorial: " ^ message
   ^ " Reload the save made at the checkpoint's start and run it again.")

let log steps line = steps.log ("SV map tutorial: " ^ line)
let press steps = Input.press steps.submit
let wait steps = Input.wait steps.submit

let wait_for steps ~timeout_ms check =
  Input.wait_for ~submit:steps.submit ~now:steps.now ~read:steps.read_screen
    ~timeout_ms check

(* One timed tilt of the left stick, held [ms]. *)
type tilt = { x : float; y : float; ms : int }

let sticks steps = List.iter (fun t -> Input.stick steps.submit (t.x, t.y) t.ms)

let save_screen s : Sv_actions.Tutorial_save.screen =
  {
    menu_open = Option.is_some s.main_menu;
    overworld = s.overworld;
    yes_no = s.yes_no;
    dialog = s.dialog;
  }

let save_steps steps : Sv_actions.Tutorial_save.game_steps =
  {
    read_screen = (fun () -> save_screen (steps.read_screen ()));
    submit = steps.submit;
    now = steps.now;
    log = steps.log;
  }

(* A walk: the tilt held until a dialog box shows ({!Sv_walk.Story_walk}). *)
let walk_limit_ms = 60_000

let story_screen s : Sv_walk.Story_walk.screen =
  { dialog = s.dialog <> No_dialog; overworld = s.overworld }

let walk_steps steps : Sv_walk.Story_walk.game_steps =
  {
    read_screen = (fun () -> story_screen (steps.read_screen ()));
    submit = steps.submit;
    now = steps.now;
    failed;
  }

let walk_until_dialog_at steps stick =
  Sv_walk.Story_walk.until_dialog ~stick
    ~failure_text:"no dialog box showed within 60 s of walking."
    ~race:(fun cs ~stop -> steps.race cs ~stop:(fun s -> stop (story_screen s)))
    (walk_steps steps) Directional ~limit_ms:walk_limit_ms

let walk steps t = walk_until_dialog_at steps (t.x, t.y)

(* The dialog cleared: A at each advance arrow until none for [quiet]. *)
let clear_dialog steps ~quiet_ms =
  let rec go () =
    match
      wait_for steps ~timeout_ms:quiet_ms (fun s -> s.dialog = Finished)
    with
    | Some _ ->
        press steps Wire.A;
        go ()
    | None -> ()
  in
  go ()

(* The dialog cleared until the overworld shows, A also at the white A button;
   60 s at most. *)
let overworld_limit_ms = 60_000
let wanted s = s.dialog = Finished || s.white_a || s.overworld

let rec until_overworld steps ~seen =
  match wait_for steps ~timeout_ms:overworld_limit_ms wanted with
  | None ->
      Error
        (failed "dialog_failed"
           "no dialog, item card or overworld within 60 s outside.")
  | Some s when s.dialog = Finished || s.white_a ->
      press steps Wire.A;
      until_overworld steps ~seen:true
  | Some _ when seen -> Ok ()
  | Some _ ->
      wait steps Input.poll_ms;
      until_overworld steps ~seen

(* The map opened from the overworld, its tutorial cleared. *)
let map_wait_ms = 10_000
let map_limit_ms = 120_000

(* A map read counts once it holds [map_settle_ms]: the map's opening
   animation shows the exit before the rotate hint, and the tutorial comes up
   about 1 s after the map. *)
let map_settle_ms = 2000

let held steps (s : screen) =
  wait steps map_settle_ms;
  let later = steps.read_screen () in
  if later.map = s.map then Some later else None

let settled_read steps =
  let s = steps.read_screen () in
  if s.map = Not_shown then Some s else held steps s

let rec fix_map steps ~deadline =
  if steps.now () >= deadline then
    Error
      (failed "map_failed" "the map's fixed view did not show within 2 min.")
  else
    let again () = fix_map steps ~deadline in
    match settled_read steps with
    | None -> again ()
    | Some s -> fix_map_on steps s again

and fix_map_on steps s again =
  match s.map with
  | Fixed ->
      log steps "map in fixed view.";
      Ok ()
  | Tutorial ->
      press steps Wire.A;
      again ()
  | Rotating ->
      log steps "map in rotating view: right stick click.";
      press steps Wire.RStick;
      again ()
  | Not_shown when s.overworld ->
      press steps Wire.Y;
      again ()
  | Not_shown when s.dialog = Finished ->
      press steps Wire.B;
      again ()
  | Not_shown when s.white_a || s.yes_no <> Not_shown ->
      press steps Wire.A;
      again ()
  | Not_shown ->
      wait steps Input.poll_ms;
      again ()

let open_map steps =
  if
    Option.is_none
      (wait_for steps ~timeout_ms:map_wait_ms (fun s -> s.overworld))
  then
    Error (failed "map_failed" "no overworld within 10 s to open the map from.")
  else (
    log steps "opening the map: Y.";
    press steps Wire.Y;
    let deadline = steps.now () +. float_of_int map_limit_ms in
    fix_map steps ~deadline)

(* Leaving the phone: Y every 8 s, at most 10, until the overworld. *)
let leave_wait_ms = 8000
let leave_presses = 10

let rec leave_phone steps pressed =
  if pressed >= leave_presses then
    Error (failed "map_failed" "no overworld after 10 presses of Y.")
  else (
    press steps Wire.Y;
    match wait_for steps ~timeout_ms:leave_wait_ms (fun s -> s.overworld) with
    | Some _ -> Ok ()
    | None -> leave_phone steps (pressed + 1))

let stairs_wait_ms = 5000
let short_quiet_ms = 5000
let long_quiet_ms = 10_000
let dress_mash_ms = 20_000

(* The fork's tilts, in order; a walk's [ms] is unused (held until a dialog). *)
let stairs =
  [
    { x = 0.; y = 1.; ms = 3000 };
    { x = -1.; y = 0.; ms = 3000 };
    { x = 0.; y = -1.; ms = 3000 };
  ]

let to_kitchen = { x = 0.; y = -1.; ms = 2000 }
let to_mom = { x = -1.; y = 0.; ms = 0 }
let to_door = { x = 0.803; y = -0.567; ms = 2000 }
let to_clavell = { x = 1.; y = 0.; ms = 0 }

let upstairs =
  [
    { x = 1.; y = 0.; ms = 2000 };
    { x = 0.449; y = 0.922; ms = 1000 };
    { x = 0.; y = 1.; ms = 4000 };
    { x = 1.; y = 0.; ms = 4000 };
    { x = -0.141; y = -0.567; ms = 3000 };
    { x = 1.; y = 0.; ms = 2000 };
  ]

let to_living_room =
  [
    { x = -1.; y = 1.; ms = 3000 };
    { x = -1.; y = 0.; ms = 3000 };
    { x = 0.; y = -1.; ms = 4000 };
  ]

let to_sofa = { x = -1.; y = 0.; ms = 0 }
let out_of_door = { x = 0.921; y = -0.803; ms = 0 }

let downstairs steps =
  log steps "downstairs, stopped by the Skwovet.";
  sticks steps stairs;
  wait steps stairs_wait_ms;
  log steps "to the kitchen: Mom.";
  sticks steps [ to_kitchen ];
  let* () = walk steps to_mom in
  clear_dialog steps ~quiet_ms:short_quiet_ms;
  log steps "to the front door: Clavell.";
  sticks steps [ to_door ];
  let* () = walk steps to_clavell in
  clear_dialog steps ~quiet_ms:short_quiet_ms;
  Ok ()

let dress_up steps =
  log steps "upstairs to dress up.";
  sticks steps upstairs;
  Input.mash steps.submit Wire.A dress_mash_ms;
  log steps "to the living room: Clavell.";
  sticks steps to_living_room;
  let* () = walk steps to_sofa in
  clear_dialog steps ~quiet_ms:long_quiet_ms;
  Ok ()

let outside steps =
  log steps "outside: the Rotom Phone.";
  let* () = walk steps out_of_door in
  let* () = until_overworld steps ~seen:false in
  log steps "the map's tutorial.";
  let* () = open_map steps in
  leave_phone steps 0

let run steps =
  let* () = Sv_actions.Tutorial_save.run (save_steps steps) in
  let* () = downstairs steps in
  let* () = dress_up steps in
  outside steps

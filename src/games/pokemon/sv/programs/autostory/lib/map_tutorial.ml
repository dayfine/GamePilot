module Failure = Engine_run.Failure
module Input = Story_input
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

let save_screen s : Tutorial_save.screen =
  {
    menu_open = Option.is_some s.main_menu;
    yes_no = s.yes_no;
    dialog = s.dialog;
  }

let save_steps steps : Tutorial_save.game_steps =
  {
    read_screen = (fun () -> save_screen (steps.read_screen ()));
    submit = steps.submit;
    now = steps.now;
    log = steps.log;
  }

let phone_screen (s : screen) : Phone_map.screen =
  {
    overworld = s.overworld;
    dialog = s.dialog;
    yes_no = s.yes_no;
    white_a = s.white_a;
    map = s.map;
  }

let phone_steps steps : Phone_map.game_steps =
  {
    read_screen = (fun () -> phone_screen (steps.read_screen ()));
    submit = steps.submit;
    now = steps.now;
    failed;
    log = log steps;
  }

(* A walk: the tilt held until a dialog box shows. *)
let walk_step_ms = 500
let walk_limit_ms = 60_000

let walk_until_dialog_at steps (x, y) =
  let deadline = steps.now () +. float_of_int walk_limit_ms in
  let rec go () =
    if (steps.read_screen ()).dialog <> No_dialog then Ok ()
    else if steps.now () >= deadline then
      Error
        (failed "walk_failed" "no dialog box showed within 60 s of walking.")
    else (
      Input.stick steps.submit (x, y) walk_step_ms;
      go ())
  in
  go ()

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
  let phone = phone_steps steps in
  let* () = Phone_map.open_map phone in
  Phone_map.leave_phone phone

let run steps =
  let* () = Tutorial_save.run (save_steps steps) in
  let* () = downstairs steps in
  let* () = dress_up steps in
  outside steps

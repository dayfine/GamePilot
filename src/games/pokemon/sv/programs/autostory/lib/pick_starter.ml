module Failure = Engine_run.Failure
module Input = Sv_actions.Story_input
module Overworld_menu = Sv_walk.Overworld_menu
module Story_walk = Sv_walk.Story_walk
module Camera_turn = Sv_walk.Camera_turn

type screen = {
  main_menu : int option;
  menu_lit : bool;
  yes_no : Sv_readers.Yes_no.t;
  dialog : Sv_readers.Dialog_box.t;
  overworld : bool;
  map : Sv_readers.Map_screen.t;
  north : float option;
  tutorial : bool;
}

let nothing =
  {
    main_menu = None;
    menu_lit = false;
    yes_no = Not_shown;
    dialog = No_dialog;
    overworld = false;
    map = Not_shown;
    north = None;
    tutorial = false;
  }

type game_steps = {
  read_screen : unit -> screen;
  submit : Wire.command list -> unit;
  race : Wire.command list -> stop:(screen -> bool) -> bool;
  now : unit -> float;
  log : string -> unit;
}

type starter = Sv_actions.Starter_choice.t = Sprigatito | Fuecoco | Quaxly

let ( let* ) = Result.bind
let ms_per_s = 1000

let failed kind message =
  Failure.cause kind
    ("SV starter: " ^ message
   ^ " Reload the save made at the checkpoint's start and run it again.")

let log steps line = steps.log ("SV starter: " ^ line)
let press steps = Input.press steps.submit

let wait_for steps ~timeout_ms check =
  Input.wait_for ~submit:steps.submit ~now:steps.now ~read:steps.read_screen
    ~timeout_ms check

let save_screen s : Sv_actions.Tutorial_save.screen =
  {
    menu_open = s.main_menu <> None || s.menu_lit;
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

let menu_screen s : Overworld_menu.screen =
  {
    overworld = s.overworld;
    menu_open = s.main_menu <> None || s.menu_lit;
    map = s.map;
    map_region = None;
    place_menu = No_menu;
    dialog = No_dialog;
  }

let menu_steps steps : Overworld_menu.game_steps =
  {
    read_screen = (fun () -> menu_screen (steps.read_screen ()));
    read_pokecenter_icons = (fun () -> Some []);
    read_fast_travel_icons = (fun () -> Some []);
    read_map_window = (fun () -> None);
    submit = steps.submit;
    now = steps.now;
    failed;
    log = log steps;
  }

let story_screen s : Story_walk.screen =
  { dialog = s.dialog <> No_dialog; overworld = s.overworld }

let story_race steps cs ~stop =
  steps.race cs ~stop:(fun s -> stop (story_screen s))

let walk_steps steps : Story_walk.game_steps =
  {
    read_screen = (fun () -> story_screen (steps.read_screen ()));
    submit = steps.submit;
    now = steps.now;
    failed;
  }

(* From the last face at the road to the first dialog in the starter yard:
   stairs, gate, a fade and the scene's load, which takes about 20 s, so the
   limit is half again as much. *)
let door_limit_ms = 30_000
let mash_limit_ms = 360_000

let turn_steps steps : Camera_turn.game_steps =
  {
    read_north = (fun () -> (steps.read_screen ()).north);
    read_north_by_map = (fun () -> None);
    submit = steps.submit;
    unlock_minimap =
      (fun () -> Overworld_menu.unlock_minimap (menu_steps steps));
    minimap_unlocked = (fun () -> false);
    record_minimap_unlocked = ignore;
    log = steps.log;
  }

let nemona_heading_deg = 95.29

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

(* The fork's pick: the stick up and toward the starter (its x; Quaxly
   straight up) 640 ms, then 160 ms released; 20 s for each dialog step; B
   mashed 800 ms at the nickname prompt. *)
type pick = {
  choose_ms : int;
  choose_release_ms : int;
  dialog_limit_ms : int;
  nickname_mash_ms : int;
  sprigatito_x : float;
  fuecoco_x : float;
}

let pick =
  {
    choose_ms = 640;
    choose_release_ms = 160;
    dialog_limit_ms = 20_000;
    nickname_mash_ms = 800;
    sprigatito_x = -0.414;
    fuecoco_x = 0.409;
  }

let starter_tilt = function
  | Sprigatito -> (pick.sprigatito_x, 1.)
  | Fuecoco -> (pick.fuecoco_x, 1.)
  | Quaxly -> (0., 1.)

let prompt s = s.dialog <> No_dialog && s.yes_no <> Not_shown

(* The dialog cleared, A at each advance arrow, until [stop] reads; 20 s with
   neither: [dialog_failed]. *)
let dialog_failed what =
  failed "dialog_failed"
    (Printf.sprintf "no dialog arrow or %s within %d s." what
       (pick.dialog_limit_ms / ms_per_s))

let rec clear_until steps ~what stop =
  match
    wait_for steps ~timeout_ms:pick.dialog_limit_ms (fun s ->
        stop s || s.dialog = Finished)
  with
  | None -> Error (dialog_failed what)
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

let choose steps starter =
  log steps ("picking " ^ Sv_actions.Starter_choice.name starter ^ ".");
  let x, y = starter_tilt starter in
  Input.stick_with steps.submit (x, y) ~hold_ms:pick.choose_ms
    ~release_ms:pick.choose_release_ms;
  press steps Wire.A;
  let* () = clear_until steps ~what:"the take-it prompt" prompt in
  press steps Wire.A;
  let* () = clear_until steps ~what:"the nickname prompt" prompt in
  Input.mash steps.submit Wire.B pick.nickname_mash_ms;
  clear_to_overworld steps

(* X every 2 s, at most 10, until the tutorial card; then A at each card until
   none comes for 5 s. *)
let x_gap = { Input.hold = 160; release = 2000 }
let x_presses = 10
let tutorial_quiet_ms = 5000

let tutorial_failed =
  failed "tutorial_failed"
    (Printf.sprintf "no tutorial card after %d presses of X." x_presses)

let rec open_tutorial steps pressed =
  if (steps.read_screen ()).tutorial then Ok ()
  else if pressed >= x_presses then Error tutorial_failed
  else (
    Input.press_with x_gap steps.submit Wire.X;
    open_tutorial steps (pressed + 1))

let rec clear_tutorial steps =
  match wait_for steps ~timeout_ms:tutorial_quiet_ms (fun s -> s.tutorial) with
  | Some _ ->
      press steps Wire.A;
      clear_tutorial steps
  | None -> ()

let face steps =
  Camera_turn.face (turn_steps steps) ~heading_deg:nemona_heading_deg

let to_nemona steps =
  let* () = face steps in
  walk_road steps;
  let* () = face steps in
  let* () =
    Story_walk.until_dialog ~race:(story_race steps) (walk_steps steps)
      Directional ~limit_ms:door_limit_ms
  in
  log steps "at Nemona's house.";
  Story_walk.mash_until_overworld (walk_steps steps) ~limit_ms:mash_limit_ms

let run steps starter =
  let* () = Sv_actions.Tutorial_save.run (save_steps steps) in
  let* () = to_nemona steps in
  let* () = choose steps starter in
  log steps "the auto-heal tutorial.";
  let* () = open_tutorial steps 0 in
  clear_tutorial steps;
  let* () = Overworld_menu.swap_moves (menu_steps steps) in
  Overworld_menu.open_menu (menu_steps steps)

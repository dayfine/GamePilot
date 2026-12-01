module Input = Story_input

type screen = {
  menu_open : bool;
  yes_no : Sv_readers.Yes_no.t;
  dialog : Sv_readers.Dialog_box.t;
  overworld : bool;
  map : bool;
  bearing : float option;
}

let nothing =
  {
    menu_open = false;
    yes_no = Not_shown;
    dialog = No_dialog;
    overworld = false;
    map = false;
    bearing = None;
  }

type game_steps = {
  read_screen : unit -> screen;
  submit : Wire.command list -> unit;
  now : unit -> float;
  log : string -> unit;
}

let ( let* ) = Result.bind

let failed kind message =
  Engine_run.Failure.cause kind
    ("SV Nemona battle: " ^ message
   ^ " Reload the save made at the checkpoint's start and run it again.")

let log steps line = steps.log ("SV Nemona battle: " ^ line)

let save_steps steps : Tutorial_save.game_steps =
  {
    read_screen =
      (fun () ->
        let s = steps.read_screen () in
        { menu_open = s.menu_open; yes_no = s.yes_no; dialog = s.dialog });
    submit = steps.submit;
    now = steps.now;
    log = steps.log;
  }

let menu_steps steps : Overworld_menu.game_steps =
  {
    read_screen =
      (fun () ->
        let s = steps.read_screen () in
        { overworld = s.overworld; menu_open = s.menu_open; map = s.map });
    submit = steps.submit;
    now = steps.now;
    failed;
    log = log steps;
  }

let walk_steps steps : Story_walk.game_steps =
  {
    read_screen =
      (fun () ->
        let s = steps.read_screen () in
        { dialog = s.dialog <> No_dialog; overworld = s.overworld });
    submit = steps.submit;
    now = steps.now;
    failed;
  }

let turn_steps steps : Camera_turn.game_steps =
  {
    read_bearing = (fun () -> (steps.read_screen ()).bearing);
    submit = steps.submit;
    unlock_minimap =
      (fun () -> Overworld_menu.unlock_minimap (menu_steps steps));
    log = steps.log;
  }

(* The fork's legs: the camera's bearing, then the stick up for that long (none
   after the last), each 400 ms released. *)
type leg = { bearing : float; walk_ms : int }

let legs =
  [
    { bearing = 3.72; walk_ms = 3200 };
    { bearing = 4.55; walk_ms = 4800 };
    { bearing = 5.27; walk_ms = 0 };
  ]

let walk_release_ms = 400
let door_limit_ms = 20_000
let battle_limit_ms = 360_000

let rec play_legs steps = function
  | [] -> Ok ()
  | leg :: rest ->
      let* () = Camera_turn.face (turn_steps steps) leg.bearing in
      if leg.walk_ms > 0 then
        Input.stick_with steps.submit (0., 1.) ~hold_ms:leg.walk_ms
          ~release_ms:walk_release_ms;
      play_legs steps rest

let run steps =
  let* () = Tutorial_save.run (save_steps steps) in
  let* () = play_legs steps legs in
  let* () =
    Story_walk.until_dialog (walk_steps steps) Directional_spam_a
      ~limit_ms:door_limit_ms
  in
  log steps "starting the battle.";
  let* () =
    Story_walk.mash_until_overworld (walk_steps steps) ~limit_ms:battle_limit_ms
  in
  log steps "finished the battle.";
  Overworld_menu.open_menu (menu_steps steps)

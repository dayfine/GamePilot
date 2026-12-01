module Input = Story_input

type screen = {
  menu_open : bool;
  yes_no : Sv_readers.Yes_no.t;
  dialog : Sv_readers.Dialog_box.t;
  overworld : bool;
  map : bool;
  north : float option;
}

let nothing =
  {
    menu_open = false;
    yes_no = Not_shown;
    dialog = No_dialog;
    overworld = false;
    map = false;
    north = None;
  }

type game_steps = {
  read_screen : unit -> screen;
  submit : Wire.command list -> unit;
  now : unit -> float;
  log : string -> unit;
}

let ( let* ) = Result.bind

module Walk = Sv_rules.Walk_args

let failed ~name kind message =
  Engine_run.Failure.cause kind
    ("SV " ^ name ^ ": " ^ message
   ^ " Reload the save made at the checkpoint's start and run it again.")

let log steps ~name line = steps.log ("SV " ^ name ^ ": " ^ line)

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

let menu_steps steps ~name : Overworld_menu.game_steps =
  {
    read_screen =
      (fun () ->
        let s = steps.read_screen () in
        { overworld = s.overworld; menu_open = s.menu_open; map = s.map });
    submit = steps.submit;
    now = steps.now;
    failed = failed ~name;
    log = log steps ~name;
  }

let walk_steps steps ~name : Story_walk.game_steps =
  {
    read_screen =
      (fun () ->
        let s = steps.read_screen () in
        { dialog = s.dialog <> No_dialog; overworld = s.overworld });
    submit = steps.submit;
    now = steps.now;
    failed = failed ~name;
  }

let turn_steps steps ~name : Camera_turn.game_steps =
  {
    read_north = (fun () -> (steps.read_screen ()).north);
    submit = steps.submit;
    unlock_minimap =
      (fun () -> Overworld_menu.unlock_minimap (menu_steps steps ~name));
    log = steps.log;
  }

let walk_release_ms = 400
let door_limit_ms = 20_000
let mash_limit_ms = 360_000

(* A leg's walk can reach the talk early (a cutscene or a dialog, the minimap
   gone): the legs left are skipped. *)
let talk_started steps =
  let s = steps.read_screen () in
  s.dialog <> No_dialog || not s.overworld

let play_leg steps ~name ({ angle_deg; walk_ms } : Walk.leg) =
  let* () = Camera_turn.face (turn_steps steps ~name) ~heading_deg:angle_deg in
  if walk_ms > 0 then
    Input.stick_with steps.submit (0., 1.) ~hold_ms:walk_ms
      ~release_ms:walk_release_ms;
  Ok ()

(* The first leg always plays; each later one only while the talk has not
   started. *)
let play_legs steps ~name legs =
  let rec later = function
    | [] -> Ok ()
    | _ :: _ when talk_started steps ->
        log steps ~name "reached the talk; the legs left are skipped.";
        Ok ()
    | leg :: rest ->
        let* () = play_leg steps ~name leg in
        later rest
  in
  match legs with
  | [] -> Ok ()
  | leg :: rest ->
      let* () = play_leg steps ~name leg in
      later rest

let save steps = Tutorial_save.run (save_steps steps)

let walk steps ~name ({ legs; until } : Walk.t) =
  let* () = play_legs steps ~name legs in
  match until with
  | None -> Ok ()
  | Some (Dialog mode) ->
      let* () =
        Story_walk.until_dialog (walk_steps steps ~name) mode
          ~limit_ms:door_limit_ms
      in
      log steps ~name "a dialog box: the talk starts.";
      Ok ()

let mash_until_overworld steps ~name ~b_after_a =
  let* () =
    Story_walk.mash_until_overworld ~b_after_a (walk_steps steps ~name)
      ~limit_ms:mash_limit_ms
  in
  log steps ~name "back in the overworld.";
  Ok ()

let open_menu steps ~name = Overworld_menu.open_menu (menu_steps steps ~name)

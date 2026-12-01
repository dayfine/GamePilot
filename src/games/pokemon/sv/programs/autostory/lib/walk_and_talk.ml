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

type leg = { heading_deg : float; walk_ms : int }

type route = {
  name : string;
  legs : leg list;
  mode : Story_walk.mode;
  talk : string;
  talked : string;
  b_after_a : bool;
}

let failed route kind message =
  Engine_run.Failure.cause kind
    ("SV " ^ route.name ^ ": " ^ message
   ^ " Reload the save made at the checkpoint's start and run it again.")

let log steps route line = steps.log ("SV " ^ route.name ^ ": " ^ line)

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

let menu_steps steps route : Overworld_menu.game_steps =
  {
    read_screen =
      (fun () ->
        let s = steps.read_screen () in
        { overworld = s.overworld; menu_open = s.menu_open; map = s.map });
    submit = steps.submit;
    now = steps.now;
    failed = failed route;
    log = log steps route;
  }

let walk_steps steps route : Story_walk.game_steps =
  {
    read_screen =
      (fun () ->
        let s = steps.read_screen () in
        { dialog = s.dialog <> No_dialog; overworld = s.overworld });
    submit = steps.submit;
    now = steps.now;
    failed = failed route;
  }

let turn_steps steps route : Camera_turn.game_steps =
  {
    read_north = (fun () -> (steps.read_screen ()).north);
    submit = steps.submit;
    unlock_minimap =
      (fun () -> Overworld_menu.unlock_minimap (menu_steps steps route));
    log = steps.log;
  }

let nemona_battle =
  {
    name = "Nemona battle";
    legs =
      [
        { heading_deg = 146.86; walk_ms = 3200 };
        { heading_deg = 99.30; walk_ms = 4800 };
        { heading_deg = 58.05; walk_ms = 0 };
      ];
    mode = Directional_spam_a;
    talk = "starting the battle.";
    talked = "finished the battle.";
    b_after_a = false;
  }

let mom_sandwich =
  {
    name = "Mom's sandwich";
    legs =
      [
        { heading_deg = 242.54; walk_ms = 7000 };
        { heading_deg = 295.26; walk_ms = 0 };
      ];
    mode = Directional;
    talk = "get Mom's sandwich.";
    talked = "back in the overworld.";
    b_after_a = false;
  }

let catch_tutorial =
  {
    name = "catch tutorial";
    legs =
      [
        { heading_deg = 268.33; walk_ms = 2500 };
        { heading_deg = 311.87; walk_ms = 3900 };
        { heading_deg = 337.08; walk_ms = 12000 };
        { heading_deg = 282.65; walk_ms = 3500 };
        { heading_deg = 346.82; walk_ms = 0 };
      ];
    mode = Directional;
    talk = "the catch tutorial: Nemona and the Lechonk.";
    talked = "finished the catch tutorial.";
    b_after_a = true;
  }

let walk_release_ms = 400
let door_limit_ms = 20_000
let mash_limit_ms = 360_000

(* A leg's walk can reach the talk early (a cutscene or a dialog, the minimap
   gone): the legs left are skipped. *)
let talk_started steps =
  let s = steps.read_screen () in
  s.dialog <> No_dialog || not s.overworld

let play_leg steps route { heading_deg; walk_ms } =
  let* () = Camera_turn.face (turn_steps steps route) ~heading_deg in
  if walk_ms > 0 then
    Input.stick_with steps.submit (0., 1.) ~hold_ms:walk_ms
      ~release_ms:walk_release_ms;
  Ok ()

(* The first leg always plays; each later one only while the talk has not
   started. *)
let play_legs steps route legs =
  let rec later = function
    | [] -> Ok ()
    | _ :: _ when talk_started steps ->
        log steps route "reached the talk; the legs left are skipped.";
        Ok ()
    | leg :: rest ->
        let* () = play_leg steps route leg in
        later rest
  in
  match legs with
  | [] -> Ok ()
  | leg :: rest ->
      let* () = play_leg steps route leg in
      later rest

let run steps route =
  let* () = Tutorial_save.run (save_steps steps) in
  let* () = play_legs steps route route.legs in
  let walk = walk_steps steps route in
  let* () = Story_walk.until_dialog walk route.mode ~limit_ms:door_limit_ms in
  log steps route route.talk;
  let* () =
    Story_walk.mash_until_overworld ~b_after_a:route.b_after_a walk
      ~limit_ms:mash_limit_ms
  in
  log steps route route.talked;
  Overworld_menu.open_menu (menu_steps steps route)

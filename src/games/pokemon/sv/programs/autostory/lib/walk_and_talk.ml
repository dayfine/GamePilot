module Input = Story_input

type screen = {
  menu_open : bool;
  yes_no : Sv_readers.Yes_no.t;
  dialog : Sv_readers.Dialog_box.t;
  overworld : bool;
  map : Sv_readers.Map_screen.t;
  bearing : float option;
}

let nothing =
  {
    menu_open = false;
    yes_no = Not_shown;
    dialog = No_dialog;
    overworld = false;
    map = Not_shown;
    bearing = None;
  }

type game_steps = {
  read_screen : unit -> screen;
  submit : Wire.command list -> unit;
  now : unit -> float;
  log : string -> unit;
}

let ( let* ) = Result.bind

type leg =
  | Turn of { bearing : float; walk_ms : int }
  | Marker of { marker : Phone_map.marker; walk_ms : int }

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
        {
          overworld = s.overworld;
          menu_open = s.menu_open;
          map = s.map <> Not_shown;
        });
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

(* The white A button is not read on these walks. *)
let phone_screen (s : screen) : Phone_map.screen =
  {
    overworld = s.overworld;
    dialog = s.dialog;
    yes_no = s.yes_no;
    white_a = false;
    map = s.map;
  }

let phone_steps steps route : Phone_map.game_steps =
  {
    read_screen = (fun () -> phone_screen (steps.read_screen ()));
    submit = steps.submit;
    now = steps.now;
    failed = failed route;
    log = log steps route;
  }

let turn_steps steps route : Camera_turn.game_steps =
  {
    read_bearing = (fun () -> (steps.read_screen ()).bearing);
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
        Turn { bearing = 3.72; walk_ms = 3200 };
        Turn { bearing = 4.55; walk_ms = 4800 };
        Turn { bearing = 5.27; walk_ms = 0 };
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
        Turn { bearing = 2.05; walk_ms = 7000 };
        Turn { bearing = 1.13; walk_ms = 0 };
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
        Turn { bearing = 1.6; walk_ms = 2500 };
        Turn { bearing = 0.84; walk_ms = 3900 };
        Turn { bearing = 0.40; walk_ms = 12000 };
        Turn { bearing = 1.35; walk_ms = 3500 };
        Turn { bearing = 0.23; walk_ms = 0 };
      ];
    mode = Directional;
    talk = "the catch tutorial: Nemona and the Lechonk.";
    talked = "finished the catch tutorial.";
    b_after_a = true;
  }

(* The stick's release after a leg's walk: the fork's 400 ms after a camera
   turn, 160 ms after a marker. *)
let turn_release_ms = 400
let marker_release_ms = 160
let door_limit_ms = 20_000
let mash_limit_ms = 360_000

(* The player turned for one leg: its walk and the release after it. *)
let turn_for steps route = function
  | Turn { bearing; walk_ms } ->
      let* () = Camera_turn.face (turn_steps steps route) bearing in
      Ok (walk_ms, turn_release_ms)
  | Marker { marker; walk_ms } ->
      let* () = Phone_map.set_marker (phone_steps steps route) marker in
      Ok (walk_ms, marker_release_ms)

(* A leg's walk can reach the talk early (a cutscene or a dialog, the minimap
   gone): the legs left are skipped. *)
let talk_started steps =
  let s = steps.read_screen () in
  s.dialog <> No_dialog || not s.overworld

let rec play_legs ?(first = true) steps route = function
  | [] -> Ok ()
  | _ :: _ when (not first) && talk_started steps ->
      log steps route "reached the talk; the legs left are skipped.";
      Ok ()
  | leg :: rest ->
      let* walk_ms, release_ms = turn_for steps route leg in
      if walk_ms > 0 then
        Input.stick_with steps.submit (0., 1.) ~hold_ms:walk_ms ~release_ms;
      play_legs ~first:false steps route rest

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

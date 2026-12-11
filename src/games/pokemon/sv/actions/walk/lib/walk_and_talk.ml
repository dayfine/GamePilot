module Input = Sv_actions.Story_input

type screen = {
  menu_open : bool;
  dialog : Sv_readers.Dialog_box.t;
  grey_box : bool;
  overworld : bool;
  map : Sv_readers.Map_screen.t;
  map_region : Sv_readers.Map_region.t option;
  place_menu : Sv_readers.Map_place_menu.t;
  north : float option;
}

let nothing =
  {
    menu_open = false;
    dialog = No_dialog;
    grey_box = false;
    overworld = false;
    map = Not_shown;
    map_region = None;
    place_menu = No_menu;
    north = None;
  }

type game_steps = {
  read_screen : unit -> screen;
  read_position :
    map:string ->
    last:Stick_walk.Map_leg.point option ->
    (Stick_walk.Map_leg.point option, Engine_run.Failure.cause) result;
  read_map_position :
    map:string ->
    around:Sv_readers.Minimap_position.point * float ->
    Sv_readers.Minimap_position.match_result option;
  read_north_by_map : unit -> float option;
  read_battle_slot : unit -> int option;
  read_move_slot : unit -> int option;
  read_next_pokemon_prompt : unit -> int option;
  level_up : Pokemon_battle.Level_up.game_steps;
  read_pokecenter_icons : unit -> Sv_readers.Map_pokecenter_icons.icon list;
  read_fast_travel_icons : unit -> Sv_readers.Map_fast_travel_icons.icon list;
  read_ride : unit -> Sv_readers.Ride_indicator.t option;
  read_orthworm : unit -> bool;
  move_to_lead_card : unit -> (unit, string) result;
  read_lead_fainted : unit -> bool option;
  submit : Wire.command list -> unit;
  race : Wire.command list -> stop:(screen -> bool) -> bool;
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

let menu_screen ~no_dialog (s : screen) : Overworld_menu.screen =
  let overworld = s.overworld && ((not no_dialog) || s.dialog = No_dialog) in
  let { menu_open; map; map_region; place_menu; dialog; _ } = s in
  { overworld; menu_open; map; map_region; place_menu; dialog }

let menu_steps ?(no_dialog = false) steps ~name : Overworld_menu.game_steps =
  {
    read_screen = (fun () -> menu_screen ~no_dialog (steps.read_screen ()));
    read_pokecenter_icons = steps.read_pokecenter_icons;
    read_fast_travel_icons = steps.read_fast_travel_icons;
    submit = steps.submit;
    now = steps.now;
    failed = failed ~name;
    log = log steps ~name;
  }

let story_screen (s : screen) : Story_walk.screen =
  { dialog = s.dialog <> No_dialog; overworld = s.overworld }

let race_story steps cs ~stop =
  steps.race cs ~stop:(fun s -> stop (story_screen s))

let walk_steps steps ~name : Story_walk.game_steps =
  {
    read_screen = (fun () -> story_screen (steps.read_screen ()));
    submit = steps.submit;
    now = steps.now;
    failed = failed ~name;
  }

let travel_steps steps ~name : Travel_change.game_steps =
  {
    walk = walk_steps steps ~name;
    menu = menu_steps steps ~name;
    read_ride = steps.read_ride;
  }

let turn_steps steps ~name : Camera_turn.game_steps =
  {
    read_north = (fun () -> (steps.read_screen ()).north);
    read_north_by_map = steps.read_north_by_map;
    submit = steps.submit;
    unlock_minimap =
      (fun () -> Overworld_menu.unlock_minimap (menu_steps steps ~name));
    log = steps.log;
  }

let indoor_release_ms = 800
let mash_limit_ms = 360_000
let max_wild_battles = 3
let face_heading steps ~name = Camera_turn.face (turn_steps steps ~name)

let battle_screen (s : screen) : Walk_wild_battle.screen =
  {
    dialog = s.dialog <> No_dialog;
    overworld = s.overworld;
    grey_box = s.grey_box;
  }

let battle_steps steps ~name : Walk_wild_battle.game_steps =
  {
    read_screen = (fun () -> battle_screen (steps.read_screen ()));
    read_grey_box = (fun () -> (steps.read_screen ()).grey_box);
    read_battle_slot = steps.read_battle_slot;
    read_move_slot = steps.read_move_slot;
    read_next_pokemon_prompt = steps.read_next_pokemon_prompt;
    level_up = steps.level_up;
    auto_heal =
      {
        menu = menu_steps steps ~name;
        move_to_lead_card = steps.move_to_lead_card;
        read_lead_fainted = steps.read_lead_fainted;
      };
    submit = steps.submit;
    now = steps.now;
    failed = failed ~name;
    log = log steps ~name;
  }

let battle_start_steps steps ~name =
  Battle_start.story_game_steps (battle_steps steps ~name)
    ~race:(race_story steps)

(* A walk that ends in a battle fights no wild one (Battle_start). *)
let path_interrupt steps ~name ~by ~until ~wild_move ~expect_talk =
  if until = Some Walk.Battle then
    Battle_start.check_interrupt (battle_start_steps steps ~name)
  else
    Walk_wild_battle.check_interrupt (battle_steps steps ~name) ~wild_move
      ~ride:(Walk.mounted by) ~expect_talk

let hold_measured steps ~by =
  Timed_hold.hold_measured ~by ~race:(race_story steps) ~now:steps.now
    ~submit:steps.submit

let map_walk_steps steps ~name ~map ~by ~dash_from_px ~expect_talk ~until
    ~wild_move : Map_walk.game_steps =
  {
    read_position = steps.read_position ~map;
    check_interrupt =
      path_interrupt steps ~name ~by ~until ~wild_move ~expect_talk;
    face = face_heading steps ~name;
    walk_forward =
      Long_dash.forward dash_from_px ~by ~hold:(hold_measured steps)
        ~log:(log steps ~name);
    read_on_map =
      Map_check.read_point
        {
          menu = menu_steps steps ~name;
          read_position = steps.read_map_position ~map;
        };
    wait_ms = (fun ms -> Input.wait steps.submit ms);
    log = steps.log;
  }

let play_sticks steps ~name moves =
  Move_sequence.play
    ~stop:(fun () -> (steps.read_screen ()).dialog <> No_dialog)
    ~on_stop:(fun () ->
      log steps ~name "reached the talk; the sticks left are skipped.")
    (fun move ->
      Ok (Input.stick_move steps.submit move ~release_ms:indoor_release_ms))
    moves

let retry_on_wild_battle steps ~name ~wild_move f =
  Walk_wild_battle.retry_over_battle (battle_steps steps ~name) ~wild_move
    ~battles:max_wild_battles f

let hold_steps steps ~name ~by ~until ~wild_move ~face_heading :
    Timed_hold.game_steps =
  {
    race = race_story steps;
    check_interrupt =
      path_interrupt steps ~name ~by ~until ~wild_move ~expect_talk:true;
    face_heading;
    now = steps.now;
    failed = failed ~name;
    log = log steps ~name;
  }

(* Only a mounted hold races: on foot, doors and ladders hide the map. *)
let hold_legs steps ~name ~by ~until ~wild_move (first : Walk.leg) legs ~send =
  let face () =
    retry_on_wild_battle steps ~name ~wild_move (fun () ->
        face_heading steps ~name ~heading_deg:first.angle_deg)
  in
  let* () = face () in
  let hold_ms = List.fold_left (fun a (l : Walk.leg) -> a + l.walk_ms) 0 legs in
  if Walk.mounted by then
    Timed_hold.hold
      (hold_steps steps ~name ~by ~until ~wild_move ~face_heading:face)
      ~send ~hold_ms
  else Ok (send steps.submit ~hold_ms)

let play_leg steps ~name ~by ~until ~wild_move leg =
  hold_legs steps ~name ~by ~until ~wild_move leg [ leg ]
    ~send:(Timed_hold.send_forward ~by)

let play_each_leg steps ~name ~by ~until ~wild_move legs =
  Move_sequence.play
    ~stop:(fun () ->
      (* The talk came early: a dialog, or a cutscene (no minimap). *)
      let s = steps.read_screen () in
      s.dialog <> No_dialog || not s.overworld)
    ~on_stop:(fun () ->
      log steps ~name "reached the talk; the legs left are skipped.")
    (play_leg steps ~name ~by ~until ~wild_move)
    legs

(* Dash legs are one charge, as the user charged Orthworm by hand. *)
let play_legs steps ~name ~by ~until ~wild_move legs =
  match legs with
  | first :: _ :: _ when by = Walk.Ride_dash ->
      hold_legs steps ~name ~by ~until ~wild_move first legs
        ~send:(Input.dash_steered ~legs ~release_ms:Timed_hold.walk_release_ms)
  | _ -> play_each_leg steps ~name ~by ~until ~wild_move legs

let play_path steps ~name ~by ~until ~wild_move = function
  | Walk.Legs legs -> play_legs steps ~name ~by ~until ~wild_move legs
  | Walk.Route { map; start; waypoints; dash_from_px } ->
      let expect_talk = Option.is_some until || not (Walk.mounted by) in
      Map_walk.walk_route
        ?start:(Option.map Map_walk.of_point start)
        (map_walk_steps steps ~name ~map ~by ~dash_from_px ~expect_talk ~until
           ~wild_move)
        ~name ~by:(Map_walk.of_travel by)
        (List.map Map_walk.of_waypoint waypoints)
  | Walk.Sticks moves -> play_sticks steps ~name moves

let then_log steps ~name line result =
  Result.map (fun () -> log steps ~name line) result

let end_steps steps ~name ~wild_move : Walk_end.game_steps =
  {
    walk = walk_steps steps ~name;
    race = race_story steps;
    battle_start = battle_start_steps steps ~name;
    orthworm =
      {
        read_orthworm = steps.read_orthworm;
        now = steps.now;
        failed = failed ~name;
        log = log steps ~name;
      };
    retry_over_wild_battle = retry_on_wild_battle steps ~name ~wild_move;
    log = log steps ~name;
  }

let walk_on steps ~name ~travel ~ends_on_foot
    ({ by; recenter; path; until; wild_move } : Walk.t) =
  if recenter then Camera_turn.recenter (turn_steps steps ~name);
  let* () = play_path steps ~name ~by ~until ~wild_move path in
  let* () = Walk_end.finish (end_steps steps ~name ~wild_move) until in
  (* No ride indoors (a door puts the player on foot), nor Plus in a battle. *)
  let after : Walk.travel = if until = Some Enter_door then On_foot else by in
  let off = ends_on_foot && until <> Some Battle in
  let last : Walk.travel = if off then On_foot else after in
  Travel_change.after_walk travel ~walked:after ~into:last

let walk steps ~name ~from ~ends_on_foot (w : Walk.t) =
  let travel =
    Travel_change.change (travel_steps steps ~name) ~log:(log steps ~name)
  in
  Travel_change.unless_talk (travel ~from ~into:w.by) ~kept:from (fun () ->
      walk_on steps ~name ~travel ~ends_on_foot w)

let dismount steps ~name =
  Travel_change.dismount (travel_steps steps ~name) ~log:(log steps ~name)

let mash_until_overworld steps ~name ~button ~b_after_a ~stop_on_overworld =
  let race = if stop_on_overworld then Some (race_story steps) else None in
  then_log steps ~name "back in the overworld."
    (Story_walk.mash_until_overworld ~button:(Input.plan_button button)
       ~b_after_a ?race (walk_steps steps ~name) ~limit_ms:mash_limit_ms)

let talk steps ~name =
  then_log steps ~name "the talk is over: back in the overworld."
    (Story_walk.talk ~race:(race_story steps) (walk_steps steps ~name)
       ~limit_ms:mash_limit_ms)

let press_button steps ~button ~count ~wait_ms =
  Ok (Input.press_plan_button steps.submit ~button ~count ~wait_ms)

let mash_button steps ~button ~duration_ms ~wait_ms =
  Ok (Input.mash_plan_button steps.submit ~button ~duration_ms ~wait_ms)

let ensure_overworld steps ~name =
  Walk_wild_battle.retry_over_battle (battle_steps steps ~name) ~wild_move:None
    ~battles:1 (fun () ->
      Overworld_menu.ensure_overworld (menu_steps ~no_dialog:true steps ~name))

let open_menu steps ~name = Overworld_menu.open_menu (menu_steps steps ~name)

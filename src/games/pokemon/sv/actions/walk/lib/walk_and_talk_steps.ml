module Input = Sv_actions.Story_input

type screen = {
  menu_open : bool;
  dialog : Sv_readers.Dialog_box.t;
  grey_box : bool;
  overworld : bool;
  yes_no : bool;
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
    yes_no = false;
    map = Not_shown;
    map_region = None;
    place_menu = No_menu;
    north = None;
  }

type raced_frame = { screen : screen; t_ms : float; battle_slot : int option }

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
  read_map_window : unit -> Sv_readers.Gray_pgm.t option;
  read_ride : unit -> Sv_readers.Ride_indicator.t option;
  read_orthworm : unit -> bool;
  read_gym_icon : unit -> Sv_readers.Minimap_gym_icon.icon option;
  read_objective_marker : unit -> Sv_readers.Minimap_gym_icon.icon option;
  read_wild_ball : unit -> bool;
  read_talk_menu : unit -> bool;
  move_to_lead_card : unit -> (unit, string) result;
  read_lead_fainted : unit -> bool option;
  last_flee : unit -> float option;
  record_flee : float -> unit;
  minimap_unlocked : unit -> bool;
  record_minimap_unlocked : unit -> unit;
  submit : Wire.command list -> unit;
  queue : Wire.command list -> unit;
  wait_until : float -> unit;
  race : Wire.command list -> stop:(screen -> bool) -> bool;
  race_battle : Wire.command list -> stop:(raced_frame -> bool) -> bool;
  race_meadow :
    ?started:(float -> unit) ->
    ?follow:Camera_aim.landmark ->
    ?keyframe:Sv_rules.Keyframe_gate.t ->
    ?corridor:Sv_rules.Walk_args.corridor_surface ->
    ?stalled:int option ref ->
    ?far_band:Sv_readers.Gray_pgm.t option ref ->
    ground:bool ->
    Wire.command list ->
    stop:(raced_frame -> Dodge_sticks.seen -> bool) ->
    bool;
  race_corridor :
    Wire.command list ->
    stop:(screen -> Sv_readers.Minimap_corridor.t option -> bool) ->
    bool;
  on_land : map:string -> Stick_walk.Map_leg.point -> bool option;
  now : unit -> float;
  log : string -> unit;
}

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
    read_map_window = steps.read_map_window;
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

let turn_steps steps ~name : Camera_turn.game_steps =
  {
    read_north = (fun () -> (steps.read_screen ()).north);
    read_north_by_map = steps.read_north_by_map;
    submit = steps.submit;
    unlock_minimap =
      (fun () -> Overworld_menu.unlock_minimap (menu_steps steps ~name));
    minimap_unlocked = steps.minimap_unlocked;
    record_minimap_unlocked = steps.record_minimap_unlocked;
    log = steps.log;
  }

let read_camera_heading steps () =
  Option.map Camera_turn.heading_of_north_angle (steps.read_screen ()).north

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
    last_flee = steps.last_flee;
    record_flee = steps.record_flee;
    submit = steps.submit;
    now = steps.now;
    failed = failed ~name;
    log = log steps ~name;
  }

let travel_steps steps ~name : Travel_change.game_steps =
  {
    walk = walk_steps steps ~name;
    menu = menu_steps steps ~name;
    read_ride = steps.read_ride;
    wild_battle = battle_steps steps ~name;
  }

let battle_start_steps steps ~name =
  Battle_start.story_game_steps (battle_steps steps ~name)
    ~race:(race_story steps)

(* On the way to a Titan: through its talk to its battle's menu, which ends
   the path; a menu with a ball button is a wild battle, met as [wild] says. *)
let titan_interrupt steps ~name ~by ~wild () =
  match Battle_start.check_interrupt (battle_start_steps steps ~name) () with
  | Ok Map_walk.Battle_started when steps.read_wild_ball () ->
      Walk_wild_battle.check_interrupt (battle_steps steps ~name) ~wild
        ~ride:(Walk.mounted by) ~expect_talk:false ()
  | r -> r

(* A walk that ends in a battle fights no wild one (Battle_start). *)
let path_interrupt steps ~name ~by ~until ~wild ~expect_talk =
  if until = Some Walk.Battle then
    Battle_start.check_interrupt (battle_start_steps steps ~name)
  else if until = Some Walk.Titan_battle then
    titan_interrupt steps ~name ~by ~wild
  else
    Walk_wild_battle.check_interrupt (battle_steps steps ~name) ~wild
      ~ride:(Walk.mounted by) ~expect_talk

let hold_measured steps ~by =
  Timed_hold.hold_measured ~by ~race:(race_story steps) ~now:steps.now
    ~submit:steps.submit

let steer_steps steps ~map : Steer_ride.game_steps =
  {
    queue = steps.queue;
    wait_until = steps.wait_until;
    submit = steps.submit;
    read_position = steps.read_position ~map;
    read_north = (fun () -> (steps.read_screen ()).north);
    overworld = (fun () -> (steps.read_screen ()).overworld);
    now = steps.now;
    log = steps.log;
  }

(* A ride's route is steered in one hold ({!Steered_route}); on foot it is
   held and read. *)
let rider steps ~map ~by ~dash_from_px : Steer_ride.rider option =
  if Walk.mounted by then Some { steps = steer_steps steps ~map; dash_from_px }
  else None

let map_check_steps steps ~name ~map : Map_check.game_steps =
  {
    menu = menu_steps steps ~name;
    read_position = steps.read_map_position ~map;
    read_battle_menu = (fun () -> Option.is_some (steps.read_battle_slot ()));
  }

let map_walk_steps steps ~name ~map ~by ~dash_from_px ~expect_talk ~until ~wild
    : Map_walk.game_steps =
  {
    read_position = steps.read_position ~map;
    check_interrupt = path_interrupt steps ~name ~by ~until ~wild ~expect_talk;
    read_camera_heading = read_camera_heading steps;
    face = face_heading steps ~name;
    walk_forward =
      Long_dash.forward dash_from_px ~by ~hold:(hold_measured steps)
        ~log:(log steps ~name);
    read_on_map = Map_check.read_point (map_check_steps steps ~name ~map);
    wait_ms = (fun ms -> Input.wait steps.submit ms);
    log = steps.log;
  }

let retry_on_wild_battle steps ~name ~wild f =
  Walk_wild_battle.retry_over_battle (battle_steps steps ~name) ~wild
    ~battles:max_wild_battles f

let hold_steps steps ~name ~by ~until ~wild ~face_heading :
    Timed_hold.game_steps =
  {
    race = race_story steps;
    check_interrupt =
      path_interrupt steps ~name ~by ~until ~wild ~expect_talk:true;
    face_heading;
    now = steps.now;
    failed = failed ~name;
    log = log steps ~name;
  }

(* The cut a race to the battle menu saw: the first frame off the overworld
   after the last one on it, and the camera's heading there ([heading] keeps
   it across the piece's resumes). *)
let race_until_battle steps heading cs : Timed_sticks.cut option =
  let gone_at = ref None in
  let stop ({ screen; t_ms; battle_slot } : raced_frame) =
    if screen.overworld then (
      gone_at := None;
      Option.iter
        (fun n -> heading := Some (Camera_turn.heading_of_north_angle n))
        screen.north)
    else if Option.is_none !gone_at then gone_at := Some t_ms;
    Option.is_some battle_slot
  in
  if steps.race_battle cs ~stop then
    Option.map
      (fun at_ms -> { Timed_sticks.at_ms; heading_deg = !heading })
      !gone_at
  else None

(* A wide-gap race: the battle menu stops it as [race_until_battle]'s, and
   so does [turn] on an overworld frame. *)
let race_dodge steps ?follow ?keyframe ?corridor ?stalled ?far_band ~ground cs
    ~started ~turn : Dodge_sticks.stop option =
  let gone_at = ref None in
  let stopped = ref None in
  let stop ({ screen; t_ms; battle_slot } : raced_frame) seen =
    if Option.is_some battle_slot || screen.dialog <> No_dialog then (
      let at_ms = Option.value ~default:t_ms !gone_at in
      stopped := Some (Dodge_sticks.Battle { at_ms; heading_deg = None });
      true)
    else if not screen.overworld then (
      if Option.is_none !gone_at then gone_at := Some t_ms;
      false)
    else (
      gone_at := None;
      let turns = turn ~t_ms seen in
      if turns then stopped := Some (Dodge_sticks.Turn t_ms);
      turns)
  in
  if
    steps.race_meadow ~started ?follow ?keyframe ?corridor ?stalled ?far_band
      ~ground cs ~stop
  then
    match !stopped with
    | Some _ as s -> s
    | None ->
        Option.iter (fun r -> r := None) stalled;
        Some (Dodge_sticks.Turn (steps.now ()))
  else None

(* The camera's settle after a hold, as {!Switch.Landmark_aim}'s taps wait. *)
let camera_settle_ms = 300

(* Long enough for one frame of a standing race. *)
let landmark_frame_ms = 150

(* A followed landmark's placements on one fresh frame, through the meadow
   race's probes ({!Dodge_sticks.seen}'s [landmark]). *)
let read_landmark steps landmark () =
  let got = ref [] in
  let (_ : bool) =
    steps.race_meadow ~follow:landmark ~ground:false
      [ Wire.Wait { wait_ms = landmark_frame_ms } ]
      ~stop:(fun _ (seen : Dodge_sticks.seen) ->
        got := seen.landmark;
        true)
  in
  !got

let turn_camera steps ~x ~hold_ms =
  match Wire.stick x 0. with
  | Error _ -> ()
  | Ok right_stick ->
      steps.submit
        [ Wire.press ~right_stick ~hold_ms ~cooldown_ms:camera_settle_ms [] ]

let reaim_steps steps ~name landmark : Flee_reaim.game_steps =
  {
    stand_still = (fun () -> Input.wait steps.submit camera_settle_ms);
    read_sightings = read_landmark steps landmark;
    turn = turn_camera steps;
    failed = failed ~name;
    log = log steps ~name;
  }

let reaim_after_flee steps ~name landmark =
  Flee_reaim.run
    (reaim_steps steps ~name landmark)
    Sv_rules.camera_tap_rate landmark

(* Long enough for the key-frame probe's first reading, one per 200 ms. *)
let keyframe_reading_ms = 600

(* A gate's fits on one fresh reading, through the meadow race's key-frame
   probe. *)
let read_keyframe_hits steps gate () =
  let got = ref None in
  let (_ : bool) =
    steps.race_meadow ~keyframe:gate ~ground:false
      [ Wire.Wait { wait_ms = keyframe_reading_ms } ]
      ~stop:(fun _ (seen : Dodge_sticks.seen) ->
        got := seen.keyframe;
        Option.is_some seen.keyframe)
  in
  !got

(* The waypoints' fits on one fresh reading. *)
let read_waypoint_hits steps steer () =
  match Sv_rules.Keyframe_steer.probe_gate None (Some steer) with
  | Some gate -> read_keyframe_hits steps gate ()
  | None -> None

(* Stand until a reading is from after the last turn. *)
let stand_for_reading steps () =
  Input.wait steps.submit (int_of_float Sv_rules.Keyframe_steer.reading_lag_ms)

let reaim_keyframe steps ~name steer ~turned ~at_ms =
  Keyframe_reaim.run
    {
      stand_still = stand_for_reading steps;
      read_hits = read_waypoint_hits steps steer;
      turn = turn_camera steps;
      log = log steps ~name;
    }
    ~rate_deg_per_ms:Sv_rules.camera_yaw.standing steer ~turned ~at_ms

let reaim_corridor steps ~name corridor kept_far_band =
  let read_view () =
    let fresh = ref None in
    let (_ : bool) =
      steps.race_meadow ~corridor ~far_band:fresh ~ground:false
        [ Wire.Wait { wait_ms = keyframe_reading_ms } ]
        ~stop:(fun _ _ -> Option.is_some !fresh)
    in
    !fresh
  in
  ignore
    (Battle_heading.face_kept_view
       {
         kept_view = (fun () -> !kept_far_band);
         read_view;
         turn = turn_camera steps;
         log = log steps ~name;
       }
       Sv_rules.camera_tap_rate Battle_heading.After_flee
      : (float, Battle_heading.error) result)

let dodge_sticks_steps steps ?follow ?keyframe ?corridor ?stalled
    ?(ground = false) ~name ~by ~until ~wild () : Dodge_sticks.game_steps =
  let kept_far_band = ref None in
  let check_interrupt () =
    match
      path_interrupt steps ~name ~by ~until ~wild ~expect_talk:true ()
    with
    | Ok Map_walk.Battle_over as r ->
        (match (corridor, follow) with
        | Some surface, None ->
            reaim_corridor steps ~name surface kept_far_band
        | _ -> ());
        r
    | r -> r
  in
  {
    race =
      race_dodge steps ?follow ?keyframe ?corridor ?stalled
        ~far_band:kept_far_band ~ground;
    check_interrupt;
    reaim_after_flee = reaim_after_flee steps ~name;
    reaim_keyframe = reaim_keyframe steps ~name;
    now = steps.now;
    failed = failed ~name;
    log = log steps ~name;
  }

let face_back steps ~name ~wild heading_deg =
  retry_on_wild_battle steps ~name ~wild (fun () ->
      face_heading steps ~name ~heading_deg)

let timed_sticks_steps steps ~name ~by ~until ~wild : Timed_sticks.game_steps =
  let heading = ref None in
  {
    race_until_battle = race_until_battle steps heading;
    check_interrupt =
      path_interrupt steps ~name ~by ~until ~wild ~expect_talk:true;
    face_heading =
      (match (wild : Sv_rules.Walk_args.wild) with
      | Flee_and_go -> None
      | Fight _ | Flee | Abort -> Some (face_back steps ~name ~wild));
    now = steps.now;
    failed = failed ~name;
    log = log steps ~name;
  }

(* The stick held at [stick] on foot, raced against the overworld going (a
   door's fade). *)
let push_toward steps ~stick:(x, y) ~hold_ms =
  match Wire.stick x y with
  | Error _ -> false
  | Ok s ->
      race_story steps
        [ Wire.press ~left_stick:s ~hold_ms ~cooldown_ms:0 [] ]
        ~stop:(fun (s : Story_walk.screen) -> not s.overworld)

(* An end that pushes toward a minimap icon [read_icon] reads. *)
let icon_push_steps steps ~name read_icon : Gym_icon_push.game_steps =
  {
    read_icon;
    push = push_toward steps;
    now = steps.now;
    failed = failed ~name;
    log = log steps ~name;
  }

(* A wild battle's menu on screen, met as [wild] says (fought or fled). *)
let meet_wild_battle steps ~name ~wild () =
  if Option.is_none (steps.read_battle_slot ()) then Ok false
  else
    Result.map
      (fun (_ : Map_walk.interrupt) -> true)
      (Walk_wild_battle.check_interrupt (battle_steps steps ~name) ~wild
         ~ride:false ~expect_talk:false ())

let end_steps steps ~name ~wild : Walk_end.game_steps =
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
    gym_icon = icon_push_steps steps ~name steps.read_gym_icon;
    objective_marker =
      {
        marker = icon_push_steps steps ~name steps.read_objective_marker;
        read_battle_slot = steps.read_battle_slot;
        read_wild_battle = steps.read_wild_ball;
        failed = failed ~name;
        log = log steps ~name;
      };
    retry_over_wild_battle = retry_on_wild_battle steps ~name ~wild;
    meet_wild_battle = meet_wild_battle steps ~name ~wild;
    log = log steps ~name;
  }

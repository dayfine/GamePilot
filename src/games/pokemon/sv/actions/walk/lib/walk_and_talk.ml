open Walk_and_talk_steps
module Input = Sv_actions.Story_input

let ( let* ) = Result.bind

module Walk = Sv_rules.Walk_args

type screen = Walk_and_talk_steps.screen
type game_steps = Walk_and_talk_steps.game_steps

let nothing = Walk_and_talk_steps.nothing
let menu_steps = Walk_and_talk_steps.menu_steps
let battle_steps = Walk_and_talk_steps.battle_steps
let face_heading = Walk_and_talk_steps.face_heading
let indoor_release_ms = 800
let mash_limit_ms = 360_000

let play_sticks steps ~name moves =
  Move_sequence.play
    ~stop:(fun () -> (steps.read_screen ()).dialog <> No_dialog)
    ~on_stop:(fun () ->
      log steps ~name "reached the talk; the sticks left are skipped.")
    (fun move ->
      Ok (Input.stick_move steps.submit move ~release_ms:indoor_release_ms))
    moves

(* Back to back as recorded, in one batch: no rest, no read between (the
   fork's timed sequence under one run_until). Only a walk that names a
   [wild_move] or a [wild] races the batch against a wild battle's menu. *)
let play_timed_sticks steps ~name ~by ~until ~wild moves =
  match (wild : Walk.wild) with
  | Fight None ->
      (match List.filter_map (Input.stick_move_press ~release_ms:0) moves with
      | [] -> ()
      | presses -> steps.submit presses);
      Ok ()
  | Fight (Some _) | Flee | Flee_and_go | Abort ->
      Timed_sticks.play (timed_sticks_steps steps ~name ~by ~until ~wild) moves

let camera_heading steps ~name =
  Steered_legs.camera_heading (turn_steps steps ~name)

let leg_face steps ~name ~wild (first : Walk.leg) () =
  retry_on_wild_battle steps ~name ~wild (fun () ->
      face_heading steps ~name ~heading_deg:first.angle_deg)

(* A walk with a ["stay_centred"]: its holds race the corridor's reads too,
   on foot as well, and stop once {!Centre_watch} has seen the player off the
   centre line. *)
let watching watch ~stop (s : screen) corridor =
  Centre_watch.observe watch ~overworld:s.overworld corridor;
  Option.is_some (Centre_watch.off_centre watch) || stop s

let watched_steps steps watch =
  {
    steps with
    race = (fun cs ~stop -> steps.race_corridor cs ~stop:(watching watch ~stop));
  }

let off_centre steps ~name watch =
  match Centre_watch.off_centre watch with
  | Some c ->
      Error
        ((walk_steps steps ~name).failed "off_centre"
           (Centre_watch.message watch c))
  | None -> Ok ()

(* A watched ride's hold: a stop for the watch is no interrupt to resume. *)
let watched_hold_steps steps ~name ~by ~until ~wild ~face watch =
  let h =
    hold_steps
      (watched_steps steps watch)
      ~name ~by ~until ~wild ~face_heading:face
  in
  {
    h with
    Timed_hold.check_interrupt =
      (fun () ->
        let* () = off_centre steps ~name watch in
        h.check_interrupt ());
  }

let watched_hold steps ~name ~by ~until ~wild ~face watch ~send ~hold_ms =
  let* () =
    if Walk.mounted by then
      Timed_hold.hold
        (watched_hold_steps steps ~name ~by ~until ~wild ~face watch)
        ~send ~hold_ms
    else
      let race cs =
        ignore ((watched_steps steps watch).race cs ~stop:(fun _ -> false))
      in
      Ok (send race ~hold_ms)
  in
  off_centre steps ~name watch

(* Only a mounted hold races: on foot, doors and ladders hide the map. *)
let hold_legs ?watch steps ~name ~by ~until ~wild (first : Walk.leg) legs ~send
    =
  let face = leg_face steps ~name ~wild first in
  let* () = face () in
  let hold_ms = List.fold_left (fun a (l : Walk.leg) -> a + l.walk_ms) 0 legs in
  match watch with
  | Some watch ->
      watched_hold steps ~name ~by ~until ~wild ~face watch ~send ~hold_ms
  | None when Walk.mounted by ->
      Timed_hold.hold
        (hold_steps steps ~name ~by ~until ~wild ~face_heading:face)
        ~send ~hold_ms
  | None -> Ok (send steps.submit ~hold_ms)

let play_leg ?watch steps ~name ~by ~until ~wild leg =
  hold_legs ?watch steps ~name ~by ~until ~wild leg [ leg ]
    ~send:(Timed_hold.send_forward ~by)

let play_each_leg ?watch steps ~name ~by ~until ~wild legs =
  Move_sequence.play
    ~stop:(fun () ->
      (* The talk came early: a dialog, or a cutscene (no minimap). *)
      let s = steps.read_screen () in
      s.dialog <> No_dialog || not s.overworld)
    ~on_stop:(fun () ->
      log steps ~name "reached the talk; the legs left are skipped.")
    (play_leg ?watch steps ~name ~by ~until ~wild)
    legs

(* Dash legs are one charge, as the user charged Orthworm by hand. *)
let dash_charge ~by legs =
  match legs with
  | first :: _ :: _ when by = Walk.Ride_dash ->
      Some
        (first, Input.dash_steered ~legs ~release_ms:Timed_hold.walk_release_ms)
  | _ -> None

(* A leg toward an area change: on foot too the hold races, since the fade
   is what ends it ({!Area_change_hold}). *)
let area_change_leg steps ~name ~by ~until ~wild ((first : Walk.leg), legs, send)
    =
  let face = leg_face steps ~name ~wild first in
  let* () = face () in
  let hold_ms = List.fold_left (fun a (l : Walk.leg) -> a + l.walk_ms) 0 legs in
  Area_change_hold.hold
    {
      hold = hold_steps steps ~name ~by ~until ~wild ~face_heading:face;
      read_overworld = (fun () -> (steps.read_screen ()).overworld);
    }
    ~send ~hold_ms

let play_area_change_legs steps ~name ~by ~until ~wild legs =
  let pieces =
    match dash_charge ~by legs with
    | Some (first, send) -> [ (first, legs, send) ]
    | None -> List.map (fun l -> (l, [ l ], Timed_hold.send_forward ~by)) legs
  in
  Area_change_hold.until_faded ~failed:(walk_steps steps ~name).failed
    (area_change_leg steps ~name ~by ~until ~wild)
    pieces

let play_legs steps ~name ~by ~until ~wild ~stay_centred legs =
  let watch =
    Option.map
      (fun ({ max_ratio } : Walk.stay_centred) -> Centre_watch.make ~max_ratio)
      stay_centred
  in
  match (until, dash_charge ~by legs) with
  | Some Walk.Area_change, _ ->
      play_area_change_legs steps ~name ~by ~until ~wild legs
  | _, Some (first, send) ->
      hold_legs ?watch steps ~name ~by ~until ~wild first legs ~send
  | _, None -> play_each_leg ?watch steps ~name ~by ~until ~wild legs

(* A ride's steady stretch on [map] ({!Steady_ride}): the stick forward at
   {!Steady_ride.tilt}, raced as a ride's hold, and [map]'s land. *)
let steady_steps steps ~map : Steady_ride.game_steps =
  {
    ride_slowly =
      Timed_hold.ride_at_tilt ~tilt:Steady_ride.tilt ~race:(race_story steps)
        ~now:steps.now;
    on_land = steps.on_land ~map;
    read_heading =
      (fun () ->
        Option.map Camera_turn.heading_of_north_angle
          (steps.read_screen ()).north);
  }

let play_steered steps ~name ~by ~until ~wild legs =
  match (legs : Walk.leg list) with
  | [] -> Ok ()
  | first :: _ ->
      let* camera_deg =
        camera_heading steps ~name ~fallback_deg:first.angle_deg
      in
      play_timed_sticks steps ~name ~by ~until ~wild
        (Steered_legs.moves legs ~camera_deg)

let play_path steps ~name ~by ~until ~wild ~stay_centred ~steer = function
  | Walk.Legs legs when steer -> play_steered steps ~name ~by ~until ~wild legs
  | Walk.Legs legs -> play_legs steps ~name ~by ~until ~wild ~stay_centred legs
  | Walk.Route { map; start; waypoints; dash_from_px; start_unread; ride_speed }
    ->
      let expect_talk = Option.is_some until || not (Walk.mounted by) in
      Plan_route.walk ?start ~start_unread ?ride_speed
        ?rider:(rider steps ~map ~by ~dash_from_px)
        ~steady:(steady_steps steps ~map)
        (map_walk_steps steps ~name ~map ~by ~dash_from_px ~expect_talk ~until
           ~wild)
        ~name ~by waypoints
  | Walk.Sticks moves -> play_sticks steps ~name moves
  | Walk.Timed_sticks moves ->
      play_timed_sticks steps ~name ~by ~until ~wild moves

let then_log steps ~name line result =
  Result.map (fun () -> log steps ~name line) result

let walk_on steps ~name ~travel ~ends_on_foot
    ({ by; recenter; path; until; wild; stay_centred; steer } : Walk.t) =
  if recenter then Camera_turn.recenter (turn_steps steps ~name);
  let* () = play_path steps ~name ~by ~until ~wild ~stay_centred ~steer path in
  let* () = Walk_end.finish (end_steps steps ~name ~wild) until in
  (* No ride indoors (a door puts the player on foot), nor Plus in a battle. *)
  let after : Walk.travel =
    match until with Some (Enter_door | Gym_icon_door _) -> On_foot | _ -> by
  in
  let off =
    ends_on_foot
    &&
    match until with
    | Some
        (Battle | Titan_battle | Objective_marker_shown | Objective_marker_near)
      ->
        false
    | _ -> true
  in
  let last : Walk.travel = if off then On_foot else after in
  let tracked = Travel_change.after_walk travel ~walked:after ~into:last in
  (* A load may end the ride, as any event but a walk may. *)
  if until = Some Area_change then
    Result.map Travel_change.after_other_event tracked
  else tracked

let walk steps ~name ~from ~ends_on_foot (w : Walk.t) =
  let travel =
    Travel_change.change (travel_steps steps ~name) ~log:(log steps ~name)
      ~wild:w.wild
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

let mash_until_prompt = Mash_until_prompt.run_in_checkpoint

let refusing_choice_steps steps ~name : Talk_refusing_choice.game_steps =
  {
    read_screen =
      (fun () ->
        let s = steps.read_screen () in
        let choice = s.yes_no || steps.read_talk_menu () in
        { dialog = s.dialog; choice; overworld = s.overworld });
    press_a = (fun () -> Input.press steps.submit Wire.A);
    press_b = (fun () -> Input.press steps.submit Wire.B);
    wait = Input.wait steps.submit;
    now = steps.now;
    failed = (walk_steps steps ~name).failed;
  }

let refusing_choice_line : Talk_refusing_choice.outcome -> string = function
  | Talked -> "the talk is over with no choice: back in the overworld."
  | No_talk -> "no talk after A: nothing asked."

let talk_refusing_choice steps ~name ~wait_for_talk ~pass_on_no_talk ~limit_ms =
  Talk_refusing_choice.run
    (refusing_choice_steps steps ~name)
    ~wait_for_talk ~pass_on_no_talk ~limit_ms
  |> Result.map (fun o -> log steps ~name (refusing_choice_line o))

let talk steps ~name =
  then_log steps ~name "the talk is over: back in the overworld."
    (Story_walk.talk ~race:(race_story steps) (walk_steps steps ~name)
       ~limit_ms:mash_limit_ms)

let press_button steps ~button ~count ~wait_ms =
  Ok (Input.press_plan_button steps.submit ~button ~count ~wait_ms)

let mash_button steps ~button ~duration_ms ~wait_ms =
  Ok (Input.mash_plan_button steps.submit ~button ~duration_ms ~wait_ms)

let ensure_overworld steps ~name =
  Walk_wild_battle.retry_over_battle (battle_steps steps ~name)
    ~wild:(Walk.Fight None) ~battles:1 (fun () ->
      Overworld_menu.ensure_overworld (menu_steps ~no_dialog:true steps ~name))

let open_menu steps ~name = Overworld_menu.open_menu (menu_steps steps ~name)

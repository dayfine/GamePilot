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

(* The camera's heading on the last overworld frame a race saw, kept in
   [heading]: the moves are camera-relative, so after a wild battle the
   camera turns back to it before the moves left. *)
let note_heading heading (s : screen) =
  if s.overworld then
    Option.iter
      (fun n -> heading := Some (Camera_turn.heading_of_north_angle n))
      s.north

let race_reading_heading steps heading cs ~stop =
  let story (s : screen) : Story_walk.screen =
    { dialog = s.dialog <> No_dialog; overworld = s.overworld }
  in
  steps.race cs ~stop:(fun s ->
      note_heading heading s;
      stop (story s))

let unaimed steps ~name =
  (walk_steps steps ~name).failed "direction_unread"
    "no camera heading read before the wild battle; the timed sticks left are \
     camera-relative."

let face_back steps ~name ~wild_move heading_deg =
  log steps ~name
    (Printf.sprintf "turning the camera back to %.1f deg." heading_deg);
  retry_on_wild_battle steps ~name ~wild_move (fun () ->
      face_heading steps ~name ~heading_deg)

let turn_back steps ~name ~wild_move heading () =
  match !heading with
  | Some deg -> face_back steps ~name ~wild_move deg
  | None -> Error (unaimed steps ~name)

(* Back to back as recorded, in one batch, raced as a timed hold: a wild
   battle that cuts in is fought and the moves left are sent after it. *)
let play_timed_sticks steps ~name ~by ~until ~wild_move moves =
  let heading = ref None in
  let face_heading = turn_back steps ~name ~wild_move heading in
  let hold =
    {
      (hold_steps steps ~name ~by ~until ~wild_move ~face_heading) with
      race = race_reading_heading steps heading;
    }
  in
  Timed_hold.hold hold ~send:(Timed_sticks.send moves)
    ~hold_ms:(Timed_sticks.total_ms moves)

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
      Plan_route.walk ?start
        ?rider:(rider steps ~map ~by ~dash_from_px)
        (map_walk_steps steps ~name ~map ~by ~dash_from_px ~expect_talk ~until
           ~wild_move)
        ~name ~by waypoints
  | Walk.Sticks moves -> play_sticks steps ~name moves
  | Walk.Timed_sticks moves ->
      play_timed_sticks steps ~name ~by ~until ~wild_move moves

let then_log steps ~name line result =
  Result.map (fun () -> log steps ~name line) result

let walk_on steps ~name ~travel ~ends_on_foot
    ({ by; recenter; path; until; wild_move } : Walk.t) =
  if recenter then Camera_turn.recenter (turn_steps steps ~name);
  let* () = play_path steps ~name ~by ~until ~wild_move path in
  let* () = Walk_end.finish (end_steps steps ~name ~wild_move) until in
  (* No ride indoors (a door puts the player on foot), nor Plus in a battle. *)
  let after : Walk.travel =
    match until with Some (Enter_door | Gym_icon_door _) -> On_foot | _ -> by
  in
  let off = ends_on_foot && until <> Some Battle in
  let last : Walk.travel = if off then On_foot else after in
  Travel_change.after_walk travel ~walked:after ~into:last

let walk steps ~name ~from ~ends_on_foot (w : Walk.t) =
  let travel =
    Travel_change.change (travel_steps steps ~name) ~log:(log steps ~name)
      ~wild_move:w.wild_move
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
  Walk_wild_battle.retry_over_battle (battle_steps steps ~name) ~wild_move:None
    ~battles:1 (fun () ->
      Overworld_menu.ensure_overworld (menu_steps ~no_dialog:true steps ~name))

let open_menu steps ~name = Overworld_menu.open_menu (menu_steps steps ~name)

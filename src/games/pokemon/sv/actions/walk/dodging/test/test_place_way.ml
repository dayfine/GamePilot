(* The way laid from places read on a map (Sv_dodging.Place_way): each rule by a
   made-up walk. *)
open OUnit2
open Matchers
open Led_by_places

let length_ms way = Sv_motion.Stick_moves.total_ms way.moves
let int = equal_to ~printer:string_of_int

let from_the_picture_of t ms =
  way t (field (fun w -> w.worked_out.asked_ms) (float_equal ms))

let heads check =
  let heading (path : Sv_ways.Planned_path.t) =
    Route.bearing { x = path.from.x; y = path.from.y } (List.hd path.points)
  in
  path (field heading check)

let test_a_way_from_a_place _ =
  let t = lead route in
  read t ~at_ms:5_000. 0. 4.6;
  assert_that (ask t 5_000.)
    (way t
       (all_of
          [
            field
              (fun w -> w.worked_out)
              (equal_to
                 ({ asked_ms = 4_700.; start_ms = 5_350. }
                   : Sv_dodging.Way_source.worked_out));
            field length_ms (int 3_350);
          ]))

(* Through the places left, from where the player will be. *)
let test_a_path_through_the_places_left _ =
  let t = lead (through [ place 0. 3.; place 0. 10.; place 5. 30. ] route) in
  read t ~at_ms:5_000. 0. 4.6;
  assert_that (ask t 5_000.)
    (path
       (all_of
          [
            points (equal_to [ place 0. 10.; place 5. 30. ]);
            field
              (fun (path : Sv_ways.Planned_path.t) -> path.from.y)
              (float_equal ~epsilon:0.1 5.25);
          ]))

(* At the picture (6, 6.9) is ahead, when the way starts it is not. *)
let test_a_place_passed_by_its_start_is_left_out _ =
  let t = lead (through [ place 6. 6.9; place 0. 30. ] route) in
  read t ~at_ms:5_000. 0. 4.6;
  assert_that (ask t 5_000.) (path (points (equal_to [ place 0. 30. ])))

(* The place left is about 11 degrees to the right. *)
let test_it_turns_to_the_next_place _ =
  let t = lead (through [ place 5. 30. ] route) in
  read t ~at_ms:5_000. 0. 4.6;
  assert_that (ask t 5_000.)
    (way t
       (field (fun w -> (List.hd w.moves).right_stick) (equal_to (0.35, 0.))))

let test_a_way_is_begun_before_the_next _ =
  let t = lead route in
  let at t_ms y =
    read t ~at_ms:t_ms 0. y;
    ask t t_ms
  in
  assert_that (at 5_000. 4.6) (way t __);
  assert_that (at 5_400. 5.) nothing_new;
  assert_that (at 5_700. 5.3) (way t __);
  assert_that (ask t 6_100.) nothing_new

(* Two come while a way waits to begin: once that runs the newest is used, without
   another picture. *)
let test_the_newest_picture_read_meanwhile_is_kept _ =
  let t = lead route in
  read t ~at_ms:5_000. 0. 4.6;
  assert_that (ask t 5_000.) (way t __);
  read t ~at_ms:5_400. 0. 5.;
  assert_that (ask t 5_400.) nothing_new;
  read t ~at_ms:5_600. 0. 5.2;
  assert_that (ask t 5_600.) nothing_new;
  assert_that (ask t 5_750.) (from_the_picture_of t 5_300.)

(* Turned aside since, the walk will not be where the way begins: the next place
   gives a new one at once. *)
let test_a_way_from_elsewhere_is_not_waited_for _ =
  let t = lead route in
  let aside = { (ahead 30_000) with x = 1.; y = 0. } in
  let batches = running @ [ batch ~from_ms:5_000. [ aside ] ] in
  read t ~at_ms:5_000. 0. 4.6;
  assert_that (ask t 5_000.) (way t __);
  read t ~at_ms:5_400. 0.1 4.9;
  assert_that (ask ~batches t 5_400.) (way t __)

(* The camera is turned from 5 s to 5.6 s. *)
let pushed =
  [ batch [ ahead 5_000; ahead ~camera:(0.35, 0.) 600; ahead 9_000 ] ]

(* The way begins at 5.6 s, 0.7 farther on than the player is at the next look. *)
let test_a_way_that_begins_farther_on_is_waited_for _ =
  let t = lead route in
  read t ~at_ms:4_800. 0. 4.4;
  assert_that (ask ~batches:pushed t 4_800.) (way t __);
  read t ~at_ms:4_900. 0. 4.5;
  assert_that (ask ~batches:pushed t 4_900.) nothing_new

let test_a_place_far_off_the_count_is_not_known _ =
  let t = lead route in
  read t ~at_ms:5_000. 4. 4.6;
  assert_that (ask t 5_000.) (unknown __)

let test_a_picture_is_read_once _ =
  let t = lead route in
  read t ~at_ms:5_000. 4. 4.6;
  assert_that (ask t 5_000.) (unknown __);
  nothing_new (ask t 5_100.)

(* The camera is pushed until 3.15 s after the picture: its place tells no more
   by then. *)
let test_too_old_when_the_camera_is_still _ =
  let t = lead route in
  let pushed =
    [ batch [ ahead 5_000; ahead ~camera:(0.35, 0.) 2_850; ahead 9_000 ] ]
  in
  read t ~at_ms:5_000. 0. 4.6;
  assert_that
    (ask ~batches:pushed t 5_000.)
    (unknown (contains_substring "too late"))

(* Ahead to a corner at (0, 4), which nobody asked about since, then right. *)
let test_its_course_turns_at_a_place_passed _ =
  let t = lead (through [ place 0. 0.; place 0. 4.; place 40. 4. ] route) in
  ignore (ask t 1_000.);
  let course t_ms = t.source.course !(t.estimate) ~t_ms in
  let about deg = is_some_and (float_equal ~epsilon:3. deg) in
  assert_that (course 1_500.) (about 0.);
  assert_that (course 5_900.) (about 90.)

let test_it_starts_when_the_camera_is_still _ =
  let t = lead route in
  read t ~at_ms:5_000. 0. 4.6;
  assert_that
    (ask ~batches:pushed t 5_000.)
    (way t
       (field (fun w -> w.worked_out.start_ms) (float_equal ~epsilon:1. 5_600.)))

(* By the count alone: no picture is read. *)
let test_level_ground_begins_at_its_place _ =
  let places = [ place 0. 10.; place 0. 30. ] in
  let level_at route t_ms =
    let t = lead (through places route) in
    ignore (ask t t_ms);
    t.source.on_level_ground !(t.estimate) ~t_ms
  in
  let marked = { route with level_ground = After 1 } in
  assert_that (level_at marked 9_000.) (equal_to false);
  assert_that (level_at marked 10_500.) (equal_to true);
  assert_that (level_at route 10_500.) (equal_to false)

(* It ran 4 s to a rock and pushes against it for 2 s more. *)
let test_a_player_at_a_rock_is_not_counted_on _ =
  let t = lead route in
  let look ?held_from t_ms =
    let held from_ms =
      t.estimate := Estimate.held !(t.estimate) ~from_ms ~to_ms:t_ms
    in
    Option.iter held held_from;
    ignore (ask t t_ms)
  in
  let ahead_at t_ms = (Estimate.at !(t.estimate) ~t_ms).y in
  let about = float_equal ~epsilon:0.15 in
  List.iter look [ 1_000.; 2_000.; 3_000.; 4_000.; 4_900. ];
  look ~held_from:4_000. 5_000.;
  assert_that (ahead_at 5_000.) (about 4.);
  look ~held_from:4_000. 6_000.;
  assert_that (ahead_at 6_000.) (about 4.);
  look 7_000.;
  assert_that (ahead_at 7_000.) (about 5.)

(* A camera given with it is there at every event. *)
let test_its_ground_and_camera_are_those_given _ =
  let tilt = Sv_ways.Path_sticks.Tilt { by = 0.1; from = 0.3 } in
  let rec camera =
    {
      Source.camera_left_alone with
      wish =
        (fun _ ~on_level_ground:_ ~downhill:_ ~t_ms:_ ~start_ms:_ ->
          (tilt, camera));
    }
  in
  let hazards : Route.hazard list =
    [
      {
        id = "rock";
        kind = Rock;
        points = [ place 2. 6.; place 4. 6.; place 4. 9. ];
      };
    ]
  in
  let way =
    Way.make { route with hazards }
      ~read:(fun _ -> None)
      ~read_in_battle:(fun () -> None)
  in
  let t = lead route in
  t.source <- Way.source way ~camera;
  let outline = Sv_ways.Ground_room.(outline (known hazards)) in
  let as_given () =
    let wish, _ =
      Source.camera_wish t.source !(t.estimate) ~t_ms:0. ~start_ms:0.
    in
    assert_that wish (equal_to tilt);
    assert_that t.source.ground (equal_to outline)
  in
  as_given ();
  nothing_new (ask t 1_000.);
  as_given ()

(* {1 Without a place} *)

let wall_across ~y : Route.hazard =
  { id = "wall"; kind = Wall; points = [ place (-90.) y; place 90. y ] }

(* A wall across the whole route far on: no way leads to the goal, but the place
   read is known, and the way here is free. *)
let test_a_wall_far_on_does_not_stop_it _ =
  let hazards = [ wall_across ~y:25. ] in
  let t = lead { route with hazards } in
  let runs_on t_ms y =
    read t ~at_ms:t_ms 0. y;
    assert_that (ask t t_ms) (way t (field length_ms (int 2_000)))
  in
  List.iter2 runs_on [ 5_000.; 6_000.; 8_000. ] [ 4.6; 5.6; 7.6 ]

let test_it_leads_on_before_the_sticks_run_out _ =
  let t = lead route in
  let short = [ batch [ ahead 4_000 ] ] in
  assert_that (ask ~batches:short t 2_500.) nothing_new;
  assert_that
    (ask ~batches:short t 3_100.)
    (way t (field length_ms (int 2_000)))

(* The sticks run out within a second, and no picture is read. *)
let on_by_count ?(hazards = []) ?(at_ms = 4_600) places =
  let t = lead (through places { route with hazards }) in
  let batches = [ batch [ ahead (at_ms + 900) ] ] in
  ask ~batches t (float_of_int at_ms)

(* About (0, 4.9) by then: (0, 2) is passed, though no place told it. *)
let test_by_count_it_goes_on_to_the_next_place _ =
  let ahead =
    matching ~msg:"back" (fun (p : Route.point) ->
        if p.y > 5.5 then Some p.x else None)
  in
  assert_that
    (on_by_count [ place 0. 2.; place 2. 30. ])
    (path (points (elements_are [ ahead (gt (module Float_ord) 0.) ])))

(* (4, 1) is passed too, but far enough off to run back to. *)
let test_by_count_it_does_not_run_back _ =
  let ahead =
    field (fun (p : Route.point) -> p.y) (gt (module Float_ord) 5.5)
  in
  assert_that
    (on_by_count [ place 4. 1.; place 0. 30. ])
    (path (points (elements_are [ ahead ])))

(* The rock is 0.7 off the way on: near for a place counted for 5 s, but not for
   one counted for 1. *)
let test_by_count_it_keeps_off_by_the_time_counted _ =
  let corners = [ place 0.7 7.; place 2. 7.; place 2. 10.; place 0.7 10. ] in
  let rock : Route.hazard = { id = "rock"; kind = Rock; points = corners } in
  let turned_by check =
    path (points (elements_are [ field (fun (p : Route.point) -> p.x) check ]))
  in
  assert_that
    (on_by_count ~hazards:[ rock ] ~at_ms:5_000 [ place 0. 30. ])
    (turned_by (lt (module Float_ord) (-0.1)));
  let t = lead { route with hazards = [ rock ] } in
  read t ~at_ms:4_600. 0. 4.2;
  assert_that (ask t 4_600.) (way t __);
  assert_that
    (ask ~batches:(running @ [ batch ~from_ms:5_000. [ ahead 900 ] ]) t 5_300.)
    (turned_by (float_equal ~epsilon:0.05 0.))

(* The goal is behind to the right, where the camera shows nothing: the camera
   turns to it, for no longer than any way by the count. *)
let test_by_count_it_turns_back_to_a_place_behind _ =
  let t = lead (through [ place 20. (-10.) ] route) in
  let batches = [ batch [ ahead 5_500 ] ] in
  assert_that (ask ~batches t 4_600.)
    (all_of
       [
         way t (field length_ms (int 2_000));
         path (points (elements_are [ equal_to (place 20. (-10.)) ]));
       ])

(* The camera turns until the picture is too old to go by: a walk already led by
   the count goes on by it. *)
let test_led_by_count_it_goes_on_so _ =
  let t = lead route in
  let short = batch [ ahead 4_000 ] in
  assert_that (ask ~batches:[ short ] t 3_100.) (way t __);
  let turned =
    batch ~from_ms:3_450.
      [ ahead 1_550; ahead ~camera:(0.35, 0.) 2_850; ahead 9_000 ]
  in
  read t ~at_ms:5_000. 0. 4.6;
  assert_that
    (ask ~batches:[ short; turned ] t 5_000.)
    (way t (field (fun w -> w.worked_out.asked_ms) (float_equal 5_000.)))

(* As above, but led by a place: such a walk is not led on by the count. *)
let test_led_by_a_place_it_waits_for_the_next _ =
  let t = lead route in
  read t ~at_ms:5_000. 0. 4.6;
  assert_that (ask t 5_000.) (way t __);
  let turned =
    batch ~from_ms:5_350.
      [ ahead 1_550; ahead ~camera:(0.35, 0.) 2_850; ahead 9_000 ]
  in
  read t ~at_ms:7_000. 0. 6.6;
  assert_that
    (ask ~batches:(running @ [ turned ]) t 7_000.)
    (unknown (contains_substring "too late"))

(* Left round the rock is shorter, but the route comes from the right of it. *)
let test_it_goes_round_on_the_route's_side _ =
  let points_of_rock =
    [ place (-0.8) 7.; place 1.2 7.; place 1.2 12.; place (-0.8) 12. ]
  in
  let rock : Route.hazard =
    { id = "rock"; kind = Rock; points = points_of_rock }
  in
  let places = [ place 3. 4.; place 0. 14. ] in
  let t = lead (through places { route with hazards = [ rock ] }) in
  read t ~at_ms:5_000. 0. 4.6;
  assert_that (ask t 5_000.)
    (path
       (points
          (each
             (field (fun (p : Route.point) -> p.x) (ge (module Float_ord) 0.)))))

let walled_in_at x y =
  let near = 0.6 in
  let points =
    [
      place (x -. near) (y -. near);
      place (x +. near) (y -. near);
      place (x +. near) (y +. near);
      place (x -. near) (y +. near);
      place (x -. near) (y -. near);
    ]
  in
  ({ id = "walls"; kind = Wall; points } : Route.hazard)

(* Nowhere to go: 2 s straight on where the camera looks. *)
let straight_ahead_from x y =
  let at check = field (fun (p : Route.point) -> p.x) check in
  let far (p : Route.point) = p.y in
  points
    (elements_are
       [
         all_of
           [
             at (float_equal ~epsilon:0.1 x);
             field far (gt (module Float_ord) (y +. 1.5));
           ];
       ])

let test_by_count_walled_in_it_runs_straight_on _ =
  assert_that
    (on_by_count ~hazards:[ walled_in_at 0. 4.9 ] [ place 9. 30. ])
    (path (straight_ahead_from 0. 4.9))

let test_it_gives_up_after_the_limit _ =
  let t = lead route in
  assert_that (ask t 5_900.) nothing_new;
  assert_that (ask t 6_100.)
    (gives_up (contains_substring "no place believed for 6 s"))

(* {1 The two ends} *)

let ends_at =
  field (Sv_motion.Motion.(pose_after on_foot) ~before:(0., 1.) (pose 0. 0. 0.))

let near_place x y =
  all_of
    [
      field (fun p -> p.Sv_motion.Goal_walk.x) (float_equal ~epsilon:0.3 x);
      field (fun p -> p.Sv_motion.Goal_walk.y) (float_equal ~epsilon:0.3 y);
    ]

(* For 3 s, turning from a stand. *)
let test_it_sets_off_through_the_first_places _ =
  let corner = through [ place 1. 1.; place 2. 2. ] route in
  let far = through [ place 0. 20. ] route in
  assert_that (opening corner) (ends_at (near_place 2. 2.));
  assert_that (opening far) (ends_at (near_place 0. 3.))

(* (3, -2) is beside the start, and behind it. *)
let test_it_sets_off_past_a_place_behind _ =
  let behind = through [ place 3. (-2.); place 0. 20. ] route in
  assert_that (opening behind) (ends_at (near_place 0. 3.))

(* A wall just ahead, and the place to the right: a push held from before would
   cross the wall, and no way would lead to the place. *)
let test_it_sets_off_from_a_stand _ =
  let points = [ place (-9.) 0.05; place 9. 0.05 ] in
  let hazards : Route.hazard list = [ { id = "wall"; kind = Wall; points } ] in
  let beside = through [ place 3. (-0.5) ] { route with hazards } in
  assert_that (opening beside) (ends_at (near_place 2.65 (-0.6)))

(* No way leads past the wall to the goal: it sets off to the first place, 27
   degrees to the right, not straight ahead or to the goal. *)
let test_a_wall_far_on_does_not_change_how_it_sets_off _ =
  let hazards = [ wall_across ~y:25. ] in
  let beside = through [ place 3. 6.; place 3. 30. ] { route with hazards } in
  assert_that (opening beside) (ends_at (near_place 0.85 1.7))

(* A rock 1 to the left: where the route begins the place is certain, so the way
   to the first place is free. *)
let test_a_rock_near_the_start_does_not_change_it _ =
  let points = [ place (-1.) (-1.); place (-1.) 3.; place (-2.) 1. ] in
  let rock : Route.hazard =
    { id = "rock"; kind = Rock; points = points @ [ List.hd points ] }
  in
  let hazards = [ rock; wall_across ~y:25. ] in
  let beside = through [ place 3. 6.; place 3. 30. ] { route with hazards } in
  assert_that (opening beside) (ends_at (near_place 0.85 1.7))

let test_it_sets_off_where_the_route_begins _ =
  let from = pose 3. 1. 90. in
  let path = opening_path (through [ place 20. 1. ] { route with from }) in
  assert_that path
    (all_of
       [
         field (fun (p : Sv_ways.Planned_path.t) -> p.from) (equal_to from);
         points (equal_to [ place 20. 1. ]);
       ])

let test_walled_in_it_sets_off_straight_ahead _ =
  let hazards = [ walled_in_at 0. 0. ] in
  let path = opening_path (through [ place 9. 30. ] { route with hazards }) in
  assert_that path (straight_ahead_from 0. 0.)

(* A corner at (0, 5.4), then right to (4, 5.4): from 1 before that on, straight
   on to the right for 2.5 s. *)
let round_the_corner ?(turning_ms = 2_900) () =
  let turn = ahead ~camera:(0.35, 0.) turning_ms in
  batch [ ahead 3_500; turn; ahead 30_000 ]

let at_the_end ?(sent = [ round_the_corner () ]) t t_ms =
  ask ~batches:sent t t_ms

let round_a_corner = through [ place 0. 0.; place 0. 5.4; place 4. 5.4 ]
let corner () = lead (round_a_corner route)

let test_past_the_last_place_it_runs_on_a_moment _ =
  let t = corner () in
  assert_that (at_the_end t 5_000.) nothing_new;
  assert_that (at_the_end t 7_500.)
    (all_of
       [
         way t (field length_ms (int 2_500));
         path
           (field
              (fun (path : Sv_ways.Planned_path.t) -> path.camera)
              (equal_to Sv_ways.Planned_path.Turns));
       ]);
  assert_that (at_the_end t 8_250.) nothing_new;
  assert_that (at_the_end t 10_300.) nothing_new;
  is_at_the_end (at_the_end t 10_400.)

(* The camera has turned to 77 degrees only. *)
let test_past_the_last_place_it_runs_the_route's_way _ =
  let t = corner () in
  let sent = [ round_the_corner ~turning_ms:2_500 () ] in
  assert_that (at_the_end ~sent t 5_000.) nothing_new;
  assert_that (at_the_end ~sent t 7_500.) (heads (float_equal ~epsilon:3. 90.))

(* A dodge back, before that run begins at 8.35 s: it is laid anew from where
   the player will be, and lasts as long from there. *)
let test_a_run_past_the_end_that_cannot_begin_is_laid_again _ =
  let t = corner () in
  assert_that (at_the_end t 5_000.) nothing_new;
  assert_that (at_the_end t 8_000.) (way t __);
  let sent =
    [
      round_the_corner ();
      batch ~from_ms:8_050. [ { (ahead 9_000) with y = -1. } ];
    ]
  in
  assert_that
    (at_the_end ~sent t 8_300.)
    (way t (field (fun w -> w.worked_out.start_ms) (float_equal 8_650.)));
  let sent = sent @ [ batch ~from_ms:8_650. [ ahead 9_000 ] ] in
  assert_that (at_the_end ~sent t 11_000.) nothing_new;
  is_at_the_end (at_the_end ~sent t 11_200.)

(* So far back that the end is not about reached any more: the walk goes on to it,
   and is not at its end yet. *)
let test_put_back_from_the_end_it_goes_on_to_it _ =
  let t = lead (round_a_corner { route with unplaced_ms = 60_000. }) in
  assert_that (at_the_end t 5_000.) nothing_new;
  assert_that (at_the_end t 7_500.) (way t __);
  let back = batch ~from_ms:7_550. [ { (ahead 9_000) with y = -1. } ] in
  let sent = [ round_the_corner (); back ] in
  assert_that (at_the_end ~sent t 7_800.) nothing_new;
  assert_that (at_the_end ~sent t 10_400.) nothing_new

let running_past_the_end () =
  let t = corner () in
  assert_that (at_the_end t 5_000.) nothing_new;
  assert_that (at_the_end t 7_500.) (way t __);
  assert_that (at_the_end t 8_250.) nothing_new;
  t

(* Places at the end, past it, and one that is not believed: it runs on for its
   2.5 s and no longer. *)
let test_places_at_the_end_change_nothing _ =
  let t = running_past_the_end () in
  let nothing_by t_ms x y =
    read t ~at_ms:t_ms ~heading:89. x y;
    assert_that (at_the_end t t_ms) nothing_new
  in
  nothing_by 8_300. 3.5 5.1;
  nothing_by 9_300. 4.6 5.1;
  nothing_by 9_800. (-9.) 4.;
  is_at_the_end (at_the_end t 10_400.)

(* It runs on 0.4 to the left of the last place. Then a place is read before that
   one and 0.6 to its left, as at a wall beside a door. *)
let test_beside_the_end_it_goes_to_it _ =
  let last = place 4.2 4.9 in
  let t = lead (through [ place 0. 0.; place 0. 4.9; last ] route) in
  assert_that (at_the_end t 5_000.) nothing_new;
  assert_that (at_the_end t 7_500.) (path (points (not_ (equal_to [ last ]))));
  assert_that (at_the_end t 8_250.) nothing_new;
  read t ~at_ms:8_300. ~heading:89. 3.5 5.5;
  assert_that (at_the_end t 8_300.) (path (points (equal_to [ last ])))

(* Its sticks lead back from the end, but no place believed says so: by the count
   alone the run is not laid again. *)
let test_by_the_count_alone_it_does_not_go_back _ =
  let t = running_past_the_end () in
  let back = batch ~from_ms:8_300. [ { (ahead 30_000) with y = -1. } ] in
  let sent = [ round_the_corner (); back ] in
  assert_that (at_the_end ~sent t 10_000.) nothing_new;
  let back_by_then = Estimate.at !(t.estimate) ~t_ms:10_000. in
  assert_that back_by_then.x (le (module Float_ord) 2.9);
  read t ~at_ms:10_100. ~heading:89. (-9.) 4.;
  assert_that (at_the_end ~sent t 10_100.) nothing_new;
  is_at_the_end (at_the_end ~sent t 10_400.)

(* The run on, from 7.85 s, was not taken, and the sticks end at 8.5 s: it is
   laid for what is left of its 2.5 s, and no longer. *)
let test_a_run_on_that_was_not_taken_is_laid_again _ =
  let t = running_past_the_end () in
  let ends = batch ~from_ms:8_300. [ ahead 200 ] in
  let sent = [ round_the_corner (); ends ] in
  assert_that
    (at_the_end ~sent t 8_350.)
    (all_of
       [
         way t (field length_ms (int 1_650));
         heads (float_equal ~epsilon:1. 90.);
       ]);
  assert_that (at_the_end ~sent t 8_400.) nothing_new;
  is_at_the_end (at_the_end ~sent t 10_400.)

(* The sticks end at 10.1 s, .25 s before the run does: so short a stand is
   left. *)
let test_a_stand_at_the_end_of_the_run_is_left _ =
  let t = running_past_the_end () in
  let ends = batch ~from_ms:8_300. [ ahead 1_800 ] in
  let sent = [ round_the_corner (); ends ] in
  assert_that (at_the_end ~sent t 9_600.) nothing_new

(* The sticks sent from 8.3 s end or stand somewhere, but not soon: at 8.35 s
   those that end are good for 1.15 s, and the stand is over by 8.5 s. *)
let test_a_stand_not_near_changes_nothing _ =
  let asks_nothing moves t_ms =
    let sent = [ round_the_corner (); batch ~from_ms:8_300. moves ] in
    assert_that (at_the_end ~sent (running_past_the_end ()) t_ms) nothing_new
  in
  asks_nothing [ ahead 1_200 ] 8_350.;
  asks_nothing [ { (ahead 100) with y = 0. }; ahead 30_000 ] 8_500.

(* They stand from 9.4 s, and then the camera is turned until 10.5 s: the next
   way could begin only after the run is over. *)
let test_a_run_on_with_no_time_left_is_not_laid_again _ =
  let t = running_past_the_end () in
  let stand = { (ahead 100) with y = 0. } in
  let moves = [ ahead 1_100; stand; ahead ~camera:(0.35, 0.) 1_000 ] in
  let sent = [ round_the_corner (); batch ~from_ms:8_300. moves ] in
  assert_that (at_the_end ~sent t 9_350.) nothing_new

(* From (0, 0) straight to (0, 6). *)
let test_a_route_of_one_place_ends_too _ =
  let t = lead (through [ place 0. 6. ] route) in
  assert_that (ask t 4_000.) nothing_new;
  assert_that (ask t 5_500.) (way t (field length_ms (int 2_500)))

(* From (3, 1) straight to (9, 1). *)
let test_its_end_is_reckoned_from_where_it_began _ =
  let from = pose 3. 1. 90. in
  let t = lead (through [ place 9. 1. ] { route with from }) in
  assert_that (ask t 5_500.) (heads (float_equal ~epsilon:1. 90.))

(* {1 After a flee} *)

(* The stick is let go at 5 s, about (0, 5), for a battle of 10 s, and runs on
   from there at once. *)
let before_the_battle = [ batch [ ahead 5_000; ahead 9_000 ] ]

let after_the_battle =
  [ batch ~from_ms:5_000. []; batch ~from_ms:15_000. [ ahead 9_000 ] ]

let into_a_battle route =
  let t = lead route in
  assert_that (ask ~batches:before_the_battle t 4_950.) nothing_new;
  t

let back t t_ms = path_on ~batches:after_the_battle t (picture t_ms)
let fled t t_ms = path_on ~batches:after_the_battle t (Fled t_ms)

(* The next place is a little to the left of the landing, about (1.2, 1.7). *)
let test_a_way_at_once_from_the_landing _ =
  let t = into_a_battle (through [ place 0. 5.5; place 0. 30. ] route) in
  read t ~at_ms:15_000. 0. 4.6;
  assert_that (fled t 15_100.)
    (way t
       (all_of
          [
            field (fun w -> w.worked_out.start_ms) (float_equal 15_450.);
            field
              (fun w -> (List.hd w.moves).right_stick)
              (equal_to (-0.35, 0.));
            field length_ms (int 6_000);
          ]))

let drop_across ~x:(left, right) ~y:(near, far) : Route.hazard =
  let points =
    [ place left near; place right near; place right far; place left far ]
  in
  { id = "drop"; kind = Drop; points }

let first_from_the_landing hazards check =
  let on = through [ place 0. 5.5; place 0. 30. ] { route with hazards } in
  assert_that (fled (into_a_battle on) 15_100.) (heads check)

(* The way on is free if the landing is right, but it may be a second off. *)
let test_it_keeps_off_a_drop_by_the_landing _ =
  let drop = drop_across ~x:(2., 6.) ~y:(2., 8.) in
  first_from_the_landing [] (gt (module Float_ord) (-20.));
  first_from_the_landing [ drop ] (lt (module Float_ord) (-20.))

(* Small and close: the way on meets it by the landing's usual error, and not by
   its rare one. *)
let test_it_keeps_off_a_small_drop_too _ =
  let drop = drop_across ~x:(1.6, 2.4) ~y:(2.5, 3.3) in
  first_from_the_landing [ drop ] (lt (module Float_ord) (-40.))

(* No way leads over the wall: on toward the goal, 45 degrees to the left. *)
let test_from_the_landing_on_in_the_walk's_direction _ =
  let hazards = [ wall_across ~y:15. ] in
  let t = into_a_battle (through [ place (-25.) 27. ] { route with hazards }) in
  assert_that (fled t 15_100.) (heads (float_equal ~epsilon:4. (-45.)))

(* The first place is ahead of the landing, but passed by where the way starts. *)
let test_from_the_landing_not_back_to_a_place_passed _ =
  let hazards = [ wall_across ~y:15. ] in
  let places = [ place (-0.41) 1.13; place (-25.) 27. ] in
  let t = into_a_battle (through places { route with hazards }) in
  assert_that (fled t 15_100.) (heads (float_equal ~epsilon:4. (-45.)))

(* A rock right of the way on, so that there are ways to try. *)
let past_a_rock =
  let points = [ place 2. 6.; place 4. 6.; place 4. 9.; place 2. 9. ] in
  let rock : Route.hazard = { id = "rock"; kind = Rock; points } in
  through [ place 0. 5.5; place 0. 30. ] { route with hazards = [ rock ] }

(* The words allocated tell how much is worked out, whatever the machine. *)
let worked_for answer =
  let before = Gc.minor_words () in
  let answer = answer () in
  (answer, Gc.minor_words () -. before)

let test_the_way_after_a_flee_is_ready_before_it _ =
  let batches = [ batch ~from_ms:5_000. [] ] in
  let over t = path_on ~batches t (Fled 15_000.) in
  let unready, all_the_work =
    let t = into_a_battle past_a_rock in
    worked_for (fun () -> over t)
  in
  let t = into_a_battle past_a_rock in
  nothing_new (path_on ~batches t (Battle_began 10_000.));
  let ready, work = worked_for (fun () -> over t) in
  assert_that ready (equal_to unready);
  assert_that work (lt (module Float_ord) (all_the_work /. 10.))

(* The battle's camera has the player to the left of the line, the count to the
   right of it: the way leads right, not left. *)
let test_the_way_from_the_battle_place _ =
  let batches = [ batch ~from_ms:5_000. [] ] in
  let turns ~shown check =
    let t = into_a_battle (through [ place 0. 5.5; place 0. 30. ] route) in
    t.in_battle := shown;
    nothing_new (path_on ~batches t (Battle_began 10_000.));
    assert_that
      (path_on ~batches t (Fled 15_000.))
      (way t (field (fun w -> fst (List.hd w.moves).right_stick) check))
  in
  turns ~shown:None (lt (module Float_ord) 0.);
  turns ~shown:(Some (pose (-2.) 0.5 0.)) (gt (module Float_ord) 0.)

let set_down_at t = Estimate.at !(t.estimate) ~t_ms:15_000.

(* A second flee, of a battle nobody told of, has nothing of the first. *)
let test_a_battle_place_is_for_its_own_flee _ =
  let t = into_a_battle route in
  let batches = [ batch ~from_ms:5_000. [] ] in
  t.in_battle := Some (pose (-2.) 0.5 0.);
  nothing_new (path_on ~batches t (Battle_began 10_000.));
  assert_that
    (path_on ~batches t (Fled 15_000.))
    (path
       (field
          (fun (p : Sv_ways.Planned_path.t) -> p.from.x)
          (float_equal ~epsilon:0.1 (-2.))));
  assert_that (set_down_at t) (near_place (-2.) 0.5);
  assert_that
    (path_on ~batches t (Fled 16_000.))
    (path
       (field
          (fun (p : Sv_ways.Planned_path.t) -> p.from.x)
          (float_equal ~epsilon:0.1 (-0.8))))

(* It stood from 2 s to 3 s, long before the battle, for which the stick was not
   let go: it is over now, not then. *)
let test_a_stand_long_before_is_not_the_battle's _ =
  let t = lead route in
  let stood = { (ahead 1_000) with y = 0. } in
  let batches = [ batch [ ahead 2_000; stood; ahead 11_000 ] ] in
  nothing_new (ask ~batches t 4_950.);
  assert_that (path_on ~batches t (Fled 10_000.)) (way t __);
  nothing_new (ask ~batches t 10_100.)

(* The camera is pushed for so long that no way is found; the flee counts all the
   same, so that the walk does not give up. *)
let test_a_flee_with_the_camera_turned _ =
  let t = into_a_battle route in
  let batches =
    [
      batch ~from_ms:5_000. [];
      batch ~from_ms:15_000. [ ahead ~camera:(0.35, 0.) 4_000; ahead 9_000 ];
    ]
  in
  assert_that (path_on ~batches t (Fled 15_100.)) (unknown __);
  nothing_new (ask ~batches t 15_200.)

(* Two off the landing, which alone would be doubted; and before the time in
   which another way begins. *)
let test_the_first_place_is_enough _ =
  let t = into_a_battle route in
  assert_that (fled t 15_000.) (way t __);
  read t ~at_ms:15_600. (-0.8) 1.7;
  assert_that (back t 15_600.) (from_the_picture_of t 15_300.)

(* The camera is still on its way from the battle's place. *)
let test_not_the_picture_just_after_it _ =
  let t = into_a_battle route in
  assert_that (fled t 15_000.) (way t __);
  read t ~at_ms:15_350. 1.2 1.4;
  nothing_new (back t 15_350.);
  read t ~at_ms:15_700. (-9.) 1.4;
  assert_that (back t 15_700.)
    (matching ~msg:"believed"
       (function Source.Run _ -> None | other -> Some other)
       __)

(* What a battle's start works out is for its end only. *)
let test_a_battle's_start_moves_nobody _ =
  let t = into_a_battle route in
  let batches = [ batch ~from_ms:5_000. [] ] in
  let before = Estimate.at !(t.estimate) ~t_ms:5_000. in
  nothing_new (path_on ~batches t (Battle_began 10_000.));
  assert_that (set_down_at t) (near_place before.x before.y)

(* The camera is turned until the picture is too old: led by the landing, it goes
   on by the count. *)
let test_led_by_the_landing_it_goes_on_so _ =
  let t = into_a_battle route in
  assert_that (fled t 15_000.) (way t __);
  let turned =
    batch ~from_ms:15_350.
      [ ahead 650; ahead ~camera:(0.35, 0.) 2_850; ahead 9_000 ]
  in
  read t ~at_ms:16_000. 1.2 2.4;
  assert_that
    (ask ~batches:(after_the_battle @ [ turned ]) t 16_000.)
    (way t (field (fun w -> w.worked_out.asked_ms) (float_equal 16_000.)))

(* The landing is just before the end of this route, and the player is well short
   of it. *)
let end_by_the_landing () =
  let t = into_a_battle (through [ place 1.2 2.5 ] route) in
  assert_that (fled t 15_000.) (way t __);
  t

let test_a_place_short_of_the_end_goes_first _ =
  let t = end_by_the_landing () in
  read t ~at_ms:15_800. 0.6 0.5;
  assert_that (back t 15_800.) (from_the_picture_of t 15_500.)

(* Read only when it runs on past the end already. *)
let test_a_place_read_past_the_end_leads_back_to_it _ =
  let t = end_by_the_landing () in
  assert_that (back t 15_800.) (way t (field length_ms (int 2_500)));
  read t ~at_ms:16_600. 0.6 0.8;
  assert_that (back t 16_600.) (from_the_picture_of t 16_300.)

let test_a_place_corrects_the_landing _ =
  let t = into_a_battle route in
  assert_that (fled t 15_100.) (way t __);
  read t ~at_ms:16_000. 1.3 1.9;
  assert_that (back t 16_000.) (from_the_picture_of t 15_700.)

let () =
  run_test_tt_main
    ("place way"
    >::: [
           "a rock near the start does not change it"
           >:: test_a_rock_near_the_start_does_not_change_it;
           "a stand not near changes nothing"
           >:: test_a_stand_not_near_changes_nothing;
           "a run on with no time left is not laid again"
           >:: test_a_run_on_with_no_time_left_is_not_laid_again;
           "a wall far on does not change how it sets off"
           >:: test_a_wall_far_on_does_not_change_how_it_sets_off;
           "by the count alone it does not go back"
           >:: test_by_the_count_alone_it_does_not_go_back;
           "a run on that was not taken is laid again"
           >:: test_a_run_on_that_was_not_taken_is_laid_again;
           "a stand at the end of the run is left"
           >:: test_a_stand_at_the_end_of_the_run_is_left;
           "a path through the places left"
           >:: test_a_path_through_the_places_left;
           "from a place" >:: test_a_way_from_a_place;
           "turns to the next" >:: test_it_turns_to_the_next_place;
           "one at a time" >:: test_a_way_is_begun_before_the_next;
           "a way from elsewhere"
           >:: test_a_way_from_elsewhere_is_not_waited_for;
           "one farther on" >:: test_a_way_that_begins_farther_on_is_waited_for;
           "a doubted place" >:: test_a_place_far_off_the_count_is_not_known;
           "each picture once" >:: test_a_picture_is_read_once;
           "too old by then" >:: test_too_old_when_the_camera_is_still;
           "its course" >:: test_its_course_turns_at_a_place_passed;
           "a still camera" >:: test_it_starts_when_the_camera_is_still;
           "level ground" >:: test_level_ground_begins_at_its_place;
           "at a rock" >:: test_a_player_at_a_rock_is_not_counted_on;
           "a wall far on" >:: test_a_wall_far_on_does_not_stop_it;
           "leads on" >:: test_it_leads_on_before_the_sticks_run_out;
           "sets off" >:: test_it_sets_off_through_the_first_places;
           "the end" >:: test_past_the_last_place_it_runs_on_a_moment;
           "after a flee" >:: test_a_way_at_once_from_the_landing;
           "ready before it" >:: test_the_way_after_a_flee_is_ready_before_it;
           "by the battle's place" >:: test_the_way_from_the_battle_place;
           "the first place" >:: test_the_first_place_is_enough;
           "just after it" >:: test_not_the_picture_just_after_it;
           "a place after it" >:: test_a_place_corrects_the_landing;
           "by count to the next place"
           >:: test_by_count_it_goes_on_to_the_next_place;
           "by count off a rock"
           >:: test_by_count_it_keeps_off_by_the_time_counted;
           "by count to a place behind"
           >:: test_by_count_it_turns_back_to_a_place_behind;
           "led on by count" >:: test_led_by_count_it_goes_on_so;
           "on the route's side" >:: test_it_goes_round_on_the_route's_side;
           "a place passed by its start"
           >:: test_a_place_passed_by_its_start_is_left_out;
           "as it was given" >:: test_its_ground_and_camera_are_those_given;
           "by count not back" >:: test_by_count_it_does_not_run_back;
           "led by a place" >:: test_led_by_a_place_it_waits_for_the_next;
           "sets off past one" >:: test_it_sets_off_past_a_place_behind;
           "sets off from a stand" >:: test_it_sets_off_from_a_stand;
           "off a drop" >:: test_it_keeps_off_a_drop_by_the_landing;
           "keeps off a small drop close to the landing"
           >:: test_it_keeps_off_a_small_drop_too;
           "in its direction"
           >:: test_from_the_landing_on_in_the_walk's_direction;
           "not back from the landing"
           >:: test_from_the_landing_not_back_to_a_place_passed;
           "its own flee" >:: test_a_battle_place_is_for_its_own_flee;
           "a stand before" >:: test_a_stand_long_before_is_not_the_battle's;
           "the camera turned" >:: test_a_flee_with_the_camera_turned;
           "gives up" >:: test_it_gives_up_after_the_limit;
           "a picture meanwhile"
           >:: test_the_newest_picture_read_meanwhile_is_kept;
           "by count walled in" >:: test_by_count_walled_in_it_runs_straight_on;
           "sets off where it begins"
           >:: test_it_sets_off_where_the_route_begins;
           "sets off walled in" >:: test_walled_in_it_sets_off_straight_ahead;
           "the end's direction"
           >:: test_past_the_last_place_it_runs_the_route's_way;
           "put back from the end"
           >:: test_put_back_from_the_end_it_goes_on_to_it;
           "short of the end" >:: test_a_place_short_of_the_end_goes_first;
           "back to the end" >:: test_a_place_read_past_the_end_leads_back_to_it;
           "places at the end" >:: test_places_at_the_end_change_nothing;
           "beside the end" >:: test_beside_the_end_it_goes_to_it;
           "one place" >:: test_a_route_of_one_place_ends_too;
           "one place from elsewhere"
           >:: test_its_end_is_reckoned_from_where_it_began;
           "a battle's start" >:: test_a_battle's_start_moves_nobody;
           "led by the landing" >:: test_led_by_the_landing_it_goes_on_so;
           "the end once more"
           >:: test_a_run_past_the_end_that_cannot_begin_is_laid_again;
         ])

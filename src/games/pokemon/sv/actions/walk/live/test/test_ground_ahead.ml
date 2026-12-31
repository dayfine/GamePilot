(* Sv_walk_live.Ground_ahead on the movement of a made-up scene: a rock ahead as
   the player runs at it, with grass or none on the ground before them. *)

open OUnit2
open Matchers
open Made_up_scene
module Ahead = Sv_walk_live.Ground_ahead
module Estimate = Sv_place.Walk_estimate
module Shown = Sv_ways.Way_shown
module Ways_ahead = Sv_ground_shape.Ways_ahead

let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }
let near_to = float_equal ~epsilon:0.1

let facing heading =
  Estimate.start Sv_motion.Loop_delays.on_console Sv_motion.Motion.on_foot
    ~tilt:Estimate.usual_tilt
    { x = 0.; y = 0.; heading }

let movement ?(miss = 0.) ?older t_ms rocks =
  let made = shifts ?older ~t_ms rocks in
  let shift (s : Sv_ground_shape.Seen_points.shift) : Wire.Pixel_shifts.shift =
    { dx = s.dx; dy = s.dy; miss = s.miss +. miss }
  in
  Wire.Pixel_shifts
    { seq = 0; t_ms; dt_ms; cols; rows; shifts = Array.map shift made.shifts }

let shown ?(t_ms = 1000.) results : Effects.measurements =
  { seq = 0; t_ms; probes = results }

(* A wall right across at this distance, by the picture's own time. *)
let wall_at ?miss ahead t_ms =
  let wall = { from = -4.; until = 4.; ahead } in
  shown ~t_ms [ ("sv.ground_ahead.shifts", movement ?miss t_ms [ wall ]) ]

let look t m = fst (Ahead.look t (facing 30.) m)

(* The overworld has shown for a while. *)
let start = look (Ahead.start ~picture) (shown ~t_ms:0. [])

(* Four pictures of a run that ends this far from what [scene] shows. *)
let run scene ahead =
  let looks i =
    let back = float_of_int (3 - i) in
    scene (ahead +. (back *. ran)) (1000. +. (float_of_int i *. dt_ms))
  in
  List.fold_left look start (List.init 4 looks)

let run_to = run (fun ahead t_ms -> wall_at ahead t_ms)

let straight_on (near : Shown.near) =
  List.filter_map
    (fun (w : Ways_ahead.way) ->
      if w.turn = 0. && w.found = Blocked then Some w.at else None)
    near.ways

let ways_seen (near : Shown.near) =
  List.filter (fun (w : Ways_ahead.way) -> w.found <> Unseen) near.ways
  |> List.length

let test_nothing_before_the_first _ =
  assert_that (Ahead.near start) is_none;
  assert_that (Ahead.near (look start (shown []))) is_none

let test_a_wall_ahead _ =
  assert_that
    (Ahead.near (run_to 1.5))
    (is_some_and
       (all_of
          [
            (* Told in steps of 0.15, by the near end of the step. *)
            field straight_on (elements_are [ near_to 1.35 ]);
            field (fun (n : Shown.near) -> n.at_ms) (float_equal 1600.);
            field (fun (n : Shown.near) -> n.camera) (near_to 30.);
          ]))

(* The daemon gives its last reading again until it has read a newer picture. *)
let test_a_reading_given_again _ =
  let ran = run_to 1.5 in
  let again, _ = Ahead.look ran (facing 90.) (wall_at 3. 1600.) in
  assert_that (Ahead.near again)
    (is_some_and (field (fun (n : Shown.near) -> n.camera) (near_to 30.)))

let test_uncertain_shifts_are_left_out _ =
  assert_that
    (Ahead.near (look start (wall_at ~miss:3. 1.5 1000.)))
    (is_some_and (field ways_seen (equal_to 0)))

(* A picture that tells nothing breaks the run: what came before is let go. *)
let test_nothing_kept_past_an_unread_picture _ =
  let unread = look (run_to 1.5) (wall_at ~miss:3. 1.3 1800.) in
  assert_that (Ahead.near unread) (is_some_and (field ways_seen (equal_to 0)))

(* In a battle the picture moves too, and after it the player may face another
   way: the ground before it is forgotten. The first two readings after it began
   in it. *)
let test_a_battle's_pictures_tell_nothing _ =
  let taken t = Option.map (fun (n : Shown.near) -> n.at_ms) (Ahead.near t) in
  let is_of ms = is_some_and (float_equal ms) in
  let battle = Ahead.hidden (run_to 1.5) in
  assert_that (taken battle) is_none;
  let first = look battle (wall_at 1.5 9_000.) in
  assert_that (taken first) is_none;
  let second = look first (wall_at 1.5 (9_000. +. dt_ms -. 1.)) in
  assert_that (taken second) is_none;
  let third = look second (wall_at 1.5 (9_000. +. dt_ms)) in
  assert_that (taken third) (is_of (9_000. +. dt_ms))

(* A run of this many seconds, or standing for them against what holds the player. *)
let go ?older ~from_s ~s t =
  let look_at t i =
    let t_ms = (from_s *. 1000.) +. (float_of_int i *. dt_ms) in
    look t (shown ~t_ms [ ("sv.ground_ahead.shifts", movement ?older t_ms []) ])
  in
  List.fold_left look_at t (List.init (int_of_float (s *. 1000. /. dt_ms)) succ)

let held_there = { straight with ahead = 0. }

let test_the_distance_gained _ =
  let ran = go ~from_s:1. ~s:26. start in
  assert_that (Ahead.gained (go ~from_s:1. ~s:20. start)) is_none;
  assert_that (Ahead.gained ran) (is_some_and (gt (module Float_ord) 20.));
  assert_that
    (Ahead.gained (go ~older:held_there ~from_s:27. ~s:26. ran))
    (is_some_and (lt (module Float_ord) 1.));
  assert_that
    (Ahead.gained (Ahead.hidden ran))
    (is_some_and (gt (module Float_ord) 20.))

(* A rock on the right that has just left the picture. *)
let test_looks_are_joined _ =
  let beside ahead t_ms =
    let rock = { from = 0.95; until = 3.; ahead } in
    shown ~t_ms [ ("sv.ground_ahead.shifts", movement t_ms [ rock ]) ]
  in
  let farthest_right (near : Shown.near) =
    List.filter_map
      (fun (w : Ways_ahead.way) -> if w.turn = 60. then Some w.found else None)
      near.ways
  in
  assert_that
    (Ahead.near (look start (beside 0.6 1600.)))
    (is_some_and
       (field farthest_right (elements_are [ equal_to Ways_ahead.Clear ])));
  assert_that
    (Ahead.near (run beside 0.6))
    (is_some_and
       (field farthest_right (elements_are [ equal_to Ways_ahead.Blocked ])))

(* A patch over the whole width of the box and a quarter of its height. *)
let grass : Wire.Blob_find.blob =
  {
    filter = 0;
    x = 600.;
    y = 420.;
    w = 720.;
    h = 60.;
    fill = 1.;
    stray = None;
    score = None;
    overlap = None;
    ground = None;
  }

let test_grass_before_the_player _ =
  let on_grass =
    let wall = wall_at 1.5 1000. in
    {
      wall with
      probes =
        ("sv.ground_ahead.grass", Wire.Find { blobs = [ grass ] })
        :: wall.probes;
    }
  in
  let share (near : Shown.near) = near.grass in
  assert_that
    (Ahead.near (look start on_grass))
    (is_some_and (field share (float_equal 0.25)));
  assert_that
    (Ahead.near (run_to 1.5))
    (is_some_and (field share (float_equal 0.)))

(* The camera looks down on ground that comes toward it, as the player runs
   straight on or across its view. *)
let test_what_is_asked_for _ =
  let shifts (p : Wire.probe_spec) =
    Option.to_list p.pixel_shifts
    |> List.map (fun (s : Wire.Pixel_shifts.params) ->
           (s.step, s.min_dt_ms, s.planes))
  in
  let nearer ~across =
    matching ~msg:"a floor that comes nearer"
      (fun (plane : Wire.Pixel_shifts.plane) ->
        let _, up, back = plane.up and right, rises, comes = plane.move_per_s in
        if up < 0. && back < 0. && rises < 0. && comes > 0. then Some right
        else None)
      across
  in
  assert_that
    (List.concat_map shifts (Ahead.held start))
    (elements_are
       [
         all_of
           [
             field (fun (step, _, _) -> step) (equal_to Made_up_scene.step);
             field (fun (_, ms, _) -> ms) (float_equal dt_ms);
             field
               (fun (_, _, planes) -> planes)
               (elements_are
                  [
                    nearer ~across:(float_equal 0.);
                    nearer ~across:(lt (module Float_ord) 0.);
                    nearer ~across:(gt (module Float_ord) 0.);
                  ]);
           ];
       ])

(* In the middle of the picture, where the ground a few steps on shows. *)
let test_grass_is_looked_for_ahead _ =
  let middles (p : Wire.probe_spec) =
    if p.id = "sv.ground_ahead.grass" then
      Some (p.box.x +. (p.box.w /. 2.), p.box.y +. (p.box.h /. 2.))
    else None
  in
  assert_that
    (List.filter_map middles (Ahead.probes start))
    (elements_are [ pair (float_equal 0.5) (float_equal 0.5) ])

(* The camera turned so far to the right between the two pictures. *)
let turning deg t_ms =
  let older = { straight with heading = -.radians deg } in
  let wall = { from = -4.; until = 4.; ahead = 1.5 } in
  shown ~t_ms [ ("sv.ground_ahead.shifts", movement ~older t_ms [ wall ]) ]

(* One point in three moves with something else than the ground, each its own
   way. *)
let partly_astray (m : Effects.measurements) =
  let astray i (s : Wire.Pixel_shifts.shift) =
    if i mod 3 > 0 then s
    else { s with dx = s.dx +. float_of_int (10 + (i mod 7)) }
  in
  let probe = function
    | id, Wire.Pixel_shifts p ->
        (id, Wire.Pixel_shifts { p with shifts = Array.mapi astray p.shifts })
    | other -> other
  in
  { m with probes = List.map probe m.probes }

(* The camera is pushed to the right, 88 a second, for pictures 200 ms apart: how
   much less than that the walk has it turn, once told of this picture. *)
let turned_less picture =
  let push : Sv_rules.Walk_args.stick_move =
    {
      x = 0.;
      y = 1.;
      right_stick = (1., 0.);
      hold_ms = 9_000;
      jump = false;
      dash = false;
    }
  in
  let asked =
    Estimate.sent (facing 0.) { asked_ms = 0.; from_ms = 0.; moves = [ push ] }
  in
  let heading t = (Estimate.at t ~t_ms:1_500.).heading in
  let _, told = Ahead.look start asked picture in
  heading asked -. heading told

let test_the_turn_seen_is_told _ =
  let less_by deg = float_equal ~epsilon:1. (17.6 -. deg) in
  assert_that (turned_less (turning 0. 1_000.)) (less_by 0.);
  assert_that (turned_less (turning 6. 1_000.)) (less_by 6.);
  assert_that (turned_less (turning (-6.) 1_000.)) (less_by (-6.))

let test_an_uncertain_turn_is_not_told _ =
  assert_that (turned_less (wall_at ~miss:3. 1.5 1_000.)) (float_equal 0.);
  assert_that (turned_less (partly_astray (turning 0. 1_000.))) (float_equal 0.)

let () =
  run_test_tt_main
    ("ground ahead"
    >::: [
           "nothing before the first" >:: test_nothing_before_the_first;
           "a wall ahead" >:: test_a_wall_ahead;
           "a reading given again" >:: test_a_reading_given_again;
           "uncertain shifts are left out"
           >:: test_uncertain_shifts_are_left_out;
           "nothing kept past an unread picture"
           >:: test_nothing_kept_past_an_unread_picture;
           "a battle's pictures tell nothing"
           >:: test_a_battle's_pictures_tell_nothing;
           "the distance gained" >:: test_the_distance_gained;
           "looks are joined" >:: test_looks_are_joined;
           "the turn seen is told" >:: test_the_turn_seen_is_told;
           "an uncertain turn is not told"
           >:: test_an_uncertain_turn_is_not_told;
           "grass before the player" >:: test_grass_before_the_player;
           "what is asked for" >:: test_what_is_asked_for;
           "grass is looked for ahead" >:: test_grass_is_looked_for_ahead;
         ])

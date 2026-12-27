(* The legs of a run through places (Sv_ways.Walk_aim). The wanted sticks follow
   this rule: a push of .35 turns the camera 1.027 degrees a frame of 33.3 ms,
   for the frames that leave it facing the next place once the turn is over; the
   straight then lasts the distance left, in whole frames. The simulated walk is
   a fake player whose way differs from its camera's heading by a fixed drift,
   moved by Sv_motion.Motion and read without error. *)
open OUnit2
open Matchers
module Aim = Sv_ways.Walk_aim
module Args = Sv_rules.Walk_args
module Route = Sv_rules.Goal_route

type pose = Sv_motion.Goal_walk.pose = { x : float; y : float; heading : float }
[@@deriving test_matcher, show]

type turn = Aim.turn = { push : float; hold_ms : int; degrees : float }
[@@deriving test_matcher, show]

let pose x y heading : Sv_motion.Goal_walk.pose = { x; y; heading }
let place x y : Route.point = { x; y }

(* A move as (right stick, ms); [None] when it does not run straight ahead. *)
let row (move : Args.stick_move) =
  match move with
  | { x = 0.; y = 1.; right_stick = push, 0.; jump = false; dash = false; _ } ->
      Some (push, move.hold_ms)
  | _ -> None

let ahead push hold_ms =
  matching ~msg:"not straight ahead" row
    (pair (float_equal push) (equal_to ~printer:string_of_int hold_ms))

let on_foot = Sv_motion.Motion.on_foot
let running = (0., 1.)
let standing = (0., 0.)
let through ?(before = running) = Aim.through on_foot ~before
let sticks = is_ok_and_holds
let out_of_reach x y = is_error_and_holds (equal_to (place x y))

let test_a_turn_then_straight _ =
  assert_that
    (through (pose 0. 0. 0.) [ place 1. 4. ])
    (sticks (elements_are [ ahead 0.35 500; ahead 0. 3633 ]))

let test_a_turn_to_the_left _ =
  assert_that
    (through (pose 2. (-1.) 100.) [ place 7. (-1.) ])
    (sticks (elements_are [ ahead (-0.35) 333; ahead 0. 4667 ]))

(* A place behind is turned to; one inside the turn's circle has no way. *)
let test_through_however_sharp_the_turn _ =
  let before = (0., 1.) and from = pose 0. 0. 0. in
  assert_that
    (Result.map
       (Sv_motion.Motion.pose_after on_foot ~before from)
       (through ~before from [ place 6. (-3.) ]))
    (is_ok_and_holds
       (match_pose
          ~x:(float_equal ~epsilon:0.1 6.)
          ~y:(float_equal ~epsilon:0.1 (-3.))
          ~heading:__));
  assert_that (through ~before from [ place 1. 0. ]) is_error

(* Ten frames of 1.027 degrees are the nearest to 10. *)
let test_one_turn _ =
  let turned push degrees =
    is_some_and
      (match_turn ~push:(float_equal push)
         ~hold_ms:(equal_to ~printer:string_of_int 333)
         ~degrees:(float_equal ~epsilon:0.01 degrees))
  in
  assert_that (Aim.turn on_foot 10.) (turned 0.35 10.27);
  assert_that (Aim.turn on_foot (-10.)) (turned (-0.35) (-10.27));
  assert_that (Aim.turn on_foot 0.4) is_none

let test_how_far_off_course_a_place_is _ =
  assert_that
    (Aim.off_course (pose 1. 1. 80.) (place 5. 1.))
    (float_equal ~epsilon:0.01 10.);
  assert_that
    (Aim.off_course (pose 1. 1. (-170.)) (place 1. (-4.)))
    (float_equal ~epsilon:0.01 (-10.))

(* The path's own corner is run after the small turn onto its first stretch. *)
let test_a_path_with_a_corner _ =
  assert_that
    (through (pose 0. 0. 80.) [ place 5. 1.; place 8. 4. ])
    (sticks
       (elements_are
          [ ahead (-0.35) 33; ahead 0. 5067; ahead (-0.35) 1300; ahead 0. 3033 ]))

let toward ~from:(x, y) ~deg far =
  let way = deg *. Float.pi /. 180. in
  place (x +. (far *. sin way)) (y +. (far *. cos way))

let rec total (moves : Args.stick_move list) =
  match moves with [] -> 0 | move :: rest -> move.hold_ms + total rest

(* The first [ms] of the moves, and the rest. *)
let rec split ms (moves : Args.stick_move list) =
  match moves with
  | move :: rest when move.hold_ms <= ms ->
      let first, left = split (ms - move.hold_ms) rest in
      (move :: first, left)
  | move :: rest when ms > 0 ->
      ( [ { move with hold_ms = ms } ],
        { move with hold_ms = move.hold_ms - ms } :: rest )
  | moves -> ([], moves)

(* 16 degrees off and 1.0 away, inside the circle of the turn; the same bearing
   further away is reached. *)
let test_a_place_too_near_to_turn_to _ =
  let start = pose 0. 0. 0. in
  assert_that
    (through start [ place 0.2757 0.9613 ])
    (out_of_reach 0.2757 0.9613);
  assert_that
    (through start [ place 0.5514 1.9226 ])
    (sticks (elements_are [ ahead 0.35 600; ahead 0. 1400 ]))

(* The corner is square: 3 on, the place lies inside the circle; 4 on, not. *)
let test_a_corner_too_tight_to_run _ =
  let start = pose 0. 0. 0. in
  assert_that (through start [ place 0. 5.; place 3. 5. ]) (out_of_reach 3. 5.);
  assert_that
    (through start [ place 0. 5.; place 4. 5. ])
    (sticks (elements_are [ ahead 0. 5000; ahead 0.35 4867; ahead 0. 1067 ]))

(* The longest camera turn among the sticks, degrees. *)
let longest_turn moves =
  let turned (move : Args.stick_move) =
    let push = Float.abs (fst move.right_stick) in
    push *. Sv_rules.Camera_turn.deg_per_ms *. float_of_int move.hold_ms
  in
  List.fold_left (fun most move -> Float.max most (turned move)) 0. moves

let ends_from ?(before = (0., 1.)) from moves =
  let ended = Sv_motion.Motion.pose_after on_foot ~before from moves in
  place ended.x ended.y

(* Sticks, if any are given, that turn at most 225 degrees at a time and end at
   the path's last place. *)
let sound from path =
  match through from path with
  | Ok moves ->
      let last = List.nth path (List.length path - 1) in
      longest_turn moves <= 225.
      && Route.distance (ends_from from moves) last < 0.1
  | Error _ -> true

(* A corner far back is run, though it takes over half a circle; one straight
   back to a near place is not. *)
let test_a_corner_that_turns_about _ =
  let start = pose 0. 0. 0. in
  let corner deg far = [ place 0. 5.; toward ~from:(0., 5.) ~deg far ] in
  let lands_on goal =
    sticks
      (field
         (fun moves -> Route.distance (ends_from start moves) goal)
         (lt (module Float_ord) 0.15))
  in
  List.iter
    (fun (deg, far) ->
      let path = corner deg far in
      assert_that (through start path) (lands_on (List.nth path 1)))
    [ (150., 8.); (170., 8.); (180., 8.); (180., 15.); (-170., 8.) ];
  let near = toward ~from:(0., 5.) ~deg:180. 4. in
  assert_that (through start [ place 0. 5.; near ]) (out_of_reach near.x near.y)

(* From a stand the run starts 100 ms late, so the same place takes another
   count of frames than on the way. *)
let test_setting_off_from_a_stand _ =
  assert_that
    (through ~before:standing (pose 0. 0. 0.) [ place 5. 5. ])
    (sticks (elements_are [ ahead 0.35 1600; ahead 0. 5700 ]))

let test_setting_off_the_other_way _ =
  let start = pose 0. 0. 0. in
  let set_off = through ~before:standing start in
  List.iter
    (fun (deg, far) ->
      let goal = toward ~from:(0., 0.) ~deg far in
      assert_that (set_off [ goal ])
        (sticks
           (field
              (fun moves ->
                Route.distance (ends_from ~before:standing start moves) goal)
              (lt (module Float_ord) 0.05))))
    [ (150., 8.); (170., 8.); (-170., 8.); (180., 15.) ];
  let near = toward ~from:(0., 0.) ~deg:180. 4. in
  assert_that (set_off [ near ]) (out_of_reach near.x near.y)

(* The first turn is about, to the right; the corner after it is run on the way. *)
let test_setting_off_through_two_places _ =
  assert_that
    (through ~before:standing (pose 1. 2. 90.)
       [ place (-4.) 1.; place (-8.) 5. ])
    (sticks
       (elements_are
          [ ahead 0.35 6867; ahead 0. 4633; ahead 0.35 467; ahead 0. 5200 ]))

(* Every way round, 1.5 to 6 away: sticks that end on the place, or none. A
   straight run may end 0.1 short, the late start. *)
let test_setting_off_never_circles _ =
  let start = pose 0. 0. 0. in
  let goals =
    List.concat_map
      (fun way ->
        List.init 10 (fun far ->
            toward ~from:(0., 0.)
              ~deg:(10. *. float_of_int (way - 17))
              (1.5 +. (0.5 *. float_of_int far))))
      (List.init 36 Fun.id)
  in
  let unsound goal =
    match through ~before:standing start [ goal ] with
    | Ok moves ->
        longest_turn moves > 225.
        || Route.distance (ends_from ~before:standing start moves) goal > 0.11
    | Error refused -> refused <> goal
  in
  let printer goals = string_of_int (List.length goals) ^ " unsound" in
  assert_that (List.filter unsound goals) (equal_to ~printer [])

let test_no_walk_in_circles _ =
  let start = pose 0. 0. 0. in
  let fars = List.init 26 (fun i -> 1. +. (0.2 *. float_of_int i)) in
  let unsound path = not (sound start path) in
  let firsts =
    List.concat_map
      (fun deg -> List.map (fun far -> [ toward ~from:(0., 0.) ~deg far ]) fars)
      (List.init 21 (fun i -> float_of_int ((2 * i) - 20)))
  in
  let corners =
    List.concat_map
      (fun deg ->
        List.map
          (fun far -> [ place 0. 5.; toward ~from:(0., 5.) ~deg far ])
          fars)
      (List.init 36 (fun i -> float_of_int ((10 * i) - 170)))
  in
  let printer paths = string_of_int (List.length paths) ^ " unsound" in
  assert_that (List.filter unsound (firsts @ corners)) (equal_to ~printer [])

let drift = 4.
let run = Sv_motion.Motion.pose_after on_foot ~before:running
let delay_ms = 800
let between_looks_ms = 2200

(* Where a walk ends whose player runs [drift] degrees right of its camera. With
   [look] each round reads the place, plays the delay, then takes up the aim. *)
let rec walk ~look ~path (player : Sv_motion.Goal_walk.pose) moves =
  if total moves = 0 then player
  else
    let first, left = split delay_ms moves in
    let read = { player with heading = player.heading -. drift } in
    let left =
      match through (run read first) path with
      | Ok aimed when look && total left > 0 -> aimed
      | Ok _ | Error _ -> left
    in
    let second, left = split between_looks_ms left in
    walk ~look ~path (run player (first @ second)) left

let ends_off ~look =
  let goal = place 0. 14. in
  let player = pose 0. 0. drift in
  let planned : Args.stick_move =
    {
      x = 0.;
      y = 1.;
      right_stick = (0., 0.);
      hold_ms = 14000;
      jump = false;
      dash = false;
    }
  in
  let ended = walk ~look ~path:[ goal ] player [ planned ] in
  Route.distance (place ended.x ended.y) goal

let test_looks_hold_a_drifting_walk_to_its_path _ =
  assert_that (ends_off ~look:false) (gt (module Float_ord) 0.9);
  assert_that (ends_off ~look:true) (lt (module Float_ord) 0.3)

let () =
  run_test_tt_main
    ("walk_aim"
    >::: [
           "a turn, then straight" >:: test_a_turn_then_straight;
           "a turn to the left" >:: test_a_turn_to_the_left;
           "however sharp the turn" >:: test_through_however_sharp_the_turn;
           "one turn" >:: test_one_turn;
           "off course" >:: test_how_far_off_course_a_place_is;
           "a path with a corner" >:: test_a_path_with_a_corner;
           "a place too near to turn to" >:: test_a_place_too_near_to_turn_to;
           "a corner too tight to run" >:: test_a_corner_too_tight_to_run;
           "a corner that turns about" >:: test_a_corner_that_turns_about;
           "setting off from a stand" >:: test_setting_off_from_a_stand;
           "setting off the other way" >:: test_setting_off_the_other_way;
           "setting off through two places"
           >:: test_setting_off_through_two_places;
           "setting off never circles" >:: test_setting_off_never_circles;
           "no walk in circles" >:: test_no_walk_in_circles;
           "looks hold a drifting walk to its path"
           >:: test_looks_hold_a_drifting_walk_to_its_path;
         ])

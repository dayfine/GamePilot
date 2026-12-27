(* The sticks from a place back onto the path (Sv_ways.Walk_aim). The wanted
   sticks follow this rule: a push of .35 turns the camera 1.027 degrees a frame
   of 33.3 ms, for the frames that leave it facing the next place once the turn
   is over; the straight then lasts the distance left, in whole frames. The
   simulated walk is a fake player whose way differs from its camera's heading
   by a fixed drift, moved by Sv_motion.Motion and read without error. *)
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

let correct ?(corner = 0.) = Aim.aim (Aim.Correcting { corner })
let set_off = Aim.aim Aim.Setting_off

let sticks =
  matching ~msg:"no sticks" (function
    | Aim.Sticks moves -> Some moves
    | Too_sharp _ | Out_of_reach _ | Nearly_there -> None)

let too_sharp =
  matching ~msg:"not too sharp" (function
    | Aim.Too_sharp off -> Some off
    | Sticks _ | Out_of_reach _ | Nearly_there -> None)

let test_a_turn_then_straight _ =
  assert_that
    (correct (pose 0. 0. 0.) [ place 1. 4. ])
    (sticks (elements_are [ ahead 0.35 500; ahead 0. 3633 ]))

let test_a_turn_to_the_left _ =
  assert_that
    (correct (pose 2. (-1.) 100.) [ place 7. (-1.) ])
    (sticks (elements_are [ ahead (-0.35) 333; ahead 0. 4667 ]))

(* A first turn no correction makes; and no way to a place in its circle. *)
let test_through_however_sharp_the_turn _ =
  let before = (0., 1.) and from = pose 0. 0. 0. in
  assert_that
    (Result.map
       (Sv_motion.Motion.(pose_after on_foot) ~before from)
       (Aim.through ~before from [ place 6. (-3.) ]))
    (is_ok_and_holds
       (match_pose
          ~x:(float_equal ~epsilon:0.1 6.)
          ~y:(float_equal ~epsilon:0.1 (-3.))
          ~heading:__));
  assert_that (Aim.through ~before from [ place 1. 0. ]) is_error

(* Ten frames of 1.027 degrees are the nearest to 10. *)
let test_one_turn _ =
  let turned push degrees =
    is_some_and
      (match_turn ~push:(float_equal push)
         ~hold_ms:(equal_to ~printer:string_of_int 333)
         ~degrees:(float_equal ~epsilon:0.01 degrees))
  in
  assert_that (Aim.turn 10.) (turned 0.35 10.27);
  assert_that (Aim.turn (-10.)) (turned (-0.35) (-10.27));
  assert_that (Aim.turn 0.4) is_none

let test_how_far_off_course_a_place_is _ =
  assert_that
    (Aim.off_course (pose 1. 1. 80.) (place 5. 1.))
    (float_equal ~epsilon:0.01 10.);
  assert_that
    (Aim.off_course (pose 1. 1. (-170.)) (place 1. (-4.)))
    (float_equal ~epsilon:0.01 (-10.))

(* The corner at the first place is the path's own: over 20 degrees, played. *)
let test_a_path_with_a_corner _ =
  assert_that
    (correct (pose 0. 0. 80.) [ place 5. 1.; place 8. 4. ])
    (sticks
       (elements_are
          [ ahead (-0.35) 33; ahead 0. 5067; ahead (-0.35) 1300; ahead 0. 3033 ]))

let test_a_turn_over_the_cap _ =
  assert_that
    (correct (pose 0. 0. 0.) [ place 5. 5. ])
    (too_sharp (float_equal ~epsilon:1e-6 45.))

let toward ~from:(x, y) ~deg far =
  let way = deg *. Float.pi /. 180. in
  place (x +. (far *. sin way)) (y +. (far *. cos way))

(* The end of a leg whose path turns 24 degrees at the first place: a walk on its
   line there, and then two that a dodge left off it, still turned a little
   away. Each is over 20 degrees off, by the path's own corner. *)
let test_the_paths_own_corner_is_no_correction _ =
  let corner = 24. in
  let from_a_dodge = [ (0., 0., 0.); (-0.45, 0., -4.); (0.3, -0.2, -9.) ] in
  let next = toward ~from:(0., 0.) ~deg:corner 4. in
  List.iter
    (fun (x, y, heading) ->
      let from = pose x y heading in
      assert_that (correct from [ next ])
        (too_sharp (gt (module Float_ord) 20.));
      assert_that (correct ~corner from [ next ]) (sticks (not_ is_empty)))
    from_a_dodge;
  (* The walk already round it. *)
  assert_that
    (correct ~corner (pose 0. 0. corner) [ next ])
    (sticks (not_ is_empty))

(* The cap still holds for what is left: past the corner, or against it. *)
let test_a_turn_over_the_cap_at_a_corner _ =
  let corner = 24. and start = pose 0. 0. 0. in
  let off deg = correct ~corner start [ toward ~from:(0., 0.) ~deg 5. ] in
  assert_that (off 43.) (sticks (not_ is_empty));
  assert_that (off 45.) (too_sharp (float_equal ~epsilon:1e-6 45.));
  assert_that (off (-19.)) (sticks (not_ is_empty));
  assert_that (off (-21.)) (too_sharp (float_equal ~epsilon:1e-6 (-21.)));
  assert_that
    (correct ~corner:(-24.) start [ toward ~from:(0., 0.) ~deg:(-43.) 5. ])
    (sticks (not_ is_empty))

let test_a_place_already_passed _ =
  assert_that
    (correct (pose 0. 0. 0.) [ place 0.9 0.; place 0. 3. ])
    (sticks (elements_are [ ahead 0. 3000 ]));
  assert_that
    (correct (pose 0. 0. 0.) [ place 0.9 0. ])
    (equal_to Aim.Nearly_there)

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

let out_of_reach x y = equal_to (Aim.Out_of_reach (place x y))

(* 16 degrees off and 1.0 away, inside the circle of the turn; the same bearing
   further away is reached. *)
let test_a_place_too_near_to_turn_to _ =
  let start = pose 0. 0. 0. in
  assert_that
    (correct start [ place 0.2757 0.9613 ])
    (out_of_reach 0.2757 0.9613);
  assert_that
    (correct start [ place 0.5514 1.9226 ])
    (sticks (elements_are [ ahead 0.35 600; ahead 0. 1400 ]))

(* The corner is square: 3 on, the place lies inside the circle; 4 on, not. *)
let test_a_corner_too_tight_to_run _ =
  let start = pose 0. 0. 0. in
  assert_that (correct start [ place 0. 5.; place 3. 5. ]) (out_of_reach 3. 5.);
  assert_that
    (correct start [ place 0. 5.; place 4. 5. ])
    (sticks (elements_are [ ahead 0. 5000; ahead 0.35 4867; ahead 0. 1067 ]))

(* The longest camera turn among the sticks, degrees. *)
let longest_turn moves =
  let turned (move : Args.stick_move) =
    let push = Float.abs (fst move.right_stick) in
    push *. Sv_rules.Camera_turn.deg_per_ms *. float_of_int move.hold_ms
  in
  List.fold_left (fun most move -> Float.max most (turned move)) 0. moves

let ends_from ?(before = (0., 1.)) from moves =
  let ended = Sv_motion.Motion.(pose_after on_foot) ~before from moves in
  place ended.x ended.y

(* Sticks, if any are given, that turn at most 225 degrees at a time and end at
   the path's last place. *)
let sound from path =
  match correct from path with
  | Aim.Sticks moves ->
      let last = List.nth path (List.length path - 1) in
      longest_turn moves <= 225.
      && Route.distance (ends_from from moves) last < 0.1
  | Too_sharp _ | Out_of_reach _ | Nearly_there -> true

(* A corner far back is run, though it takes over half a circle; one straight
   back to a near place is not. *)
let test_a_corner_that_turns_about _ =
  let start = pose 0. 0. 0. in
  let corner deg far = [ place 0. 5.; toward ~from:(0., 5.) ~deg far ] in
  let lands_on goal =
    matching ~msg:"no sticks"
      (function
        | Aim.Sticks moves -> Some (Route.distance (ends_from start moves) goal)
        | Too_sharp _ | Out_of_reach _ | Nearly_there -> None)
      (lt (module Float_ord) 0.15)
  in
  List.iter
    (fun (deg, far) ->
      let path = corner deg far in
      assert_that (correct start path) (lands_on (List.nth path 1)))
    [ (150., 8.); (170., 8.); (180., 8.); (180., 15.); (-170., 8.) ];
  let near = toward ~from:(0., 5.) ~deg:180. 4. in
  assert_that (correct start [ place 0. 5.; near ]) (out_of_reach near.x near.y)

let standing = (0., 0.)

(* From a stand the run starts 100 ms late, so the same place takes another
   count of frames than on the way. *)
let test_setting_off_from_a_stand _ =
  let start = pose 0. 0. 0. in
  assert_that
    (set_off start [ place 5. 5. ])
    (sticks (elements_are [ ahead 0.35 1600; ahead 0. 5700 ]));
  assert_that
    (correct start [ place 5. 5. ])
    (too_sharp (float_equal ~epsilon:1e-6 45.))

(* About-turns that a correction refuses. *)
let test_setting_off_the_other_way _ =
  let start = pose 0. 0. 0. in
  List.iter
    (fun (deg, far) ->
      let goal = toward ~from:(0., 0.) ~deg far in
      let distance =
        matching ~msg:"no sticks" (function
          | Aim.Sticks moves ->
              Some
                (Route.distance (ends_from ~before:standing start moves) goal)
          | Too_sharp _ | Out_of_reach _ | Nearly_there -> None)
      in
      assert_that (set_off start [ goal ])
        (distance (lt (module Float_ord) 0.05));
      (* Straight behind is as far off to the left as to the right. *)
      assert_that (correct start [ goal ])
        (too_sharp
           (matching ~msg:"no angle"
              (fun off -> Some (Float.abs off))
              (float_equal ~epsilon:1e-6 (Float.abs deg)))))
    [ (150., 8.); (170., 8.); (-170., 8.); (180., 15.) ];
  let near = toward ~from:(0., 0.) ~deg:180. 4. in
  assert_that (set_off start [ near ]) (out_of_reach near.x near.y)

(* The first turn is about, to the right; the corner after it is run on the way. *)
let test_setting_off_through_two_places _ =
  assert_that
    (set_off (pose 1. 2. 90.) [ place (-4.) 1.; place (-8.) 5. ])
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
    match set_off start [ goal ] with
    | Aim.Sticks moves ->
        longest_turn moves > 225.
        || Route.distance (ends_from ~before:standing start moves) goal > 0.11
    | Out_of_reach refused -> refused <> goal
    | Too_sharp _ | Nearly_there -> true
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
let run = Sv_motion.Motion.(pose_after on_foot) ~before:(0., 1.)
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
      match correct (run read first) path with
      | Aim.Sticks aimed when look && total left > 0 -> aimed
      | Sticks _ | Too_sharp _ | Out_of_reach _ | Nearly_there -> left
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
           "a turn over the cap" >:: test_a_turn_over_the_cap;
           "the path's own corner is no correction"
           >:: test_the_paths_own_corner_is_no_correction;
           "a turn over the cap at a corner"
           >:: test_a_turn_over_the_cap_at_a_corner;
           "a place already passed" >:: test_a_place_already_passed;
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

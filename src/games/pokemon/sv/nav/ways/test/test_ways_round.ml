(* Ways round a rock from (-1, 4) to (1, 6) (Sv_ways.Ways_round), from (0, 0) to
   (0, 10) and on to (0, 20). *)
open OUnit2
open Matchers
module Ways = Sv_ways.Ways_round
module Room = Sv_ways.Ground_room
module Route = Sv_rules.Goal_route

let place x y : Route.point = { x; y }

let hazard kind points : Route.hazard =
  { id = "it"; kind; points = List.map (fun (x, y) -> place x y) points }

let rock = hazard Rock [ (-1., 4.); (1., 4.); (1., 6.); (-1., 6.) ]
let line = [ place 0. 0.; place 0. 10.; place 0. 20. ]

let from ?(off_drops = 0.) ?(line = line) ground =
  Ways.from (Room.known ground) ~line ~off_drops

let at x y = equal_to (place x y)
let left = List.tl line

let test_straight_on_open_ground _ =
  assert_that
    (from [] (place 0. 0.) left)
    (elements_are [ elements_are [ at 0. 10.; at 0. 20. ] ])

(* Each leg's room, a tenth of a second at a time. *)
let room ground way =
  let rec go = function
    | (a : Route.point) :: (b :: _ as rest) ->
        let far = Route.distance a b in
        List.init
          (Float.to_int (far *. 10.) + 1)
          (fun k ->
            let part = Float.min 1. (float_of_int k /. 10. /. far) in
            Room.at (Room.known ground)
              {
                x = a.x +. (part *. (b.x -. a.x));
                y = a.y +. (part *. (b.y -. a.y));
              })
        @ go rest
    | _ -> []
  in
  List.fold_left Float.min infinity (go way)

let keeps ?(start = place 0. 0.) ground ~room:least =
  matching ~msg:"touches it" (fun way ->
      let least_met = room ground (start :: way) in
      if least_met >= least then Some (List.length way) else None)

let test_round_a_rock _ =
  assert_that
    (from [ rock ] (place 0. 0.) left)
    (elements_are [ keeps [ rock ] ~room:0.3 (le (module Int_ord) 5) ])

(* Where the way passes the rock: right of it, or left. *)
let sideways check =
  field
    (fun way ->
      let x (p : Route.point) = p.x in
      List.fold_left
        (fun far x -> if Float.abs x > Float.abs far then x else far)
        0. (List.map x way))
    check

let to_the_right = sideways (gt (module Float_ord) 1.)
let to_the_left = sideways (lt (module Float_ord) (-1.))

(* A drop to the right of the rock, 1.5 off it: the shortest way runs between
   them, and to the left where more room to the drop is asked for. *)
let test_keeps_off_a_drop _ =
  let drop = hazard Drop [ (2.5, 0.); (2.5, 12.) ] in
  let start = place 0.5 0. in
  assert_that (from [ rock; drop ] start left) (elements_are [ to_the_right ]);
  assert_that
    (from ~off_drops:1.2 [ rock; drop ] start left)
    (elements_are
       [ all_of [ to_the_left; keeps ~start [ drop ] ~room:1.2 __ ] ])

let test_near_the_line _ =
  let by x = [ place 0. 0.; place x 5.; place 0. 10. ] in
  let way x = from ~line:(by x) [ rock ] (place 0. 0.) [ place 0. 10. ] in
  assert_that (way 1.8) (elements_are [ to_the_right ]);
  assert_that (way (-1.8)) (elements_are [ to_the_left ])

let test_no_way_out _ =
  let wall = [ (-2., -2.); (2., -2.); (2., 2.); (-2., 2.); (-2., -2.) ] in
  assert_that (from [ hazard Wall wall ] (place 0. 0.) left) is_empty

(* The middle of the player's own cell is too near to the rock. *)
let test_from_right_at_a_rock _ =
  let start = place 1.13 6.13 in
  assert_that
    (from [ rock ] start [ place (-2.96) 2.04 ])
    (elements_are [ keeps ~start [ rock ] ~room:0.1 (gt (module Int_ord) 1) ])

let crosses hazards = Room.crosses_along (Room.known hazards)

(* The place to run to is on the other side of a line right beside the player.
   *)
let test_round_the_end_of_a_line _ =
  let ways kind x =
    let across = [ hazard kind [ (1., -3.); (1., 3.) ] ] in
    let start = place x 0. in
    from across start [ place 4. 0.5 ]
    |> List.map (fun way -> crosses across (start :: way))
  in
  let beside = [ 0.5; 0.8; 0.85; 0.9; 0.95; 0.98 ] in
  let round = each (elements_are [ equal_to false ]) in
  assert_that (List.map (ways Drop) beside) round;
  assert_that (List.map (ways Wall) beside) round

(* The middle of the place's own cell is on the player's side of the line. *)
let test_a_place_just_behind_a_line _ =
  let ways kind y =
    from
      [ hazard kind [ (0.05, -3.); (0.05, 3.) ] ]
      (place 0. 0.)
      [ place 0.09 y ]
  in
  assert_that
    [ ways Drop 0.; ways Drop 0.5; ways Wall 0.; ways Wall 0.5 ]
    (each is_empty)

(* Straight from the first place to the last leads over the drop: only the way
   that joins at the last is left. *)
let test_the_places_after_the_join _ =
  let ground = [ hazard Drop [ (-2., 5.5); (2., 5.5) ] ] in
  let start = place 0. 0. and last = place 0. 8.5 in
  assert_that
    (from ground start [ place 0. 3.; last ])
    (elements_are
       [
         all_of
           [
             field (fun way -> crosses ground (start :: way)) (equal_to false);
             field (List.mem last) (equal_to true);
           ];
       ])

(* The gap is narrower than the grid's cells need, between rocks or between walls:
   only the route's own line leads through it, at each of these slants. *)
let test_through_a_narrow_gap_on_the_line _ =
  let start = place 0. 0. in
  let gap kind (goal : Route.point) =
    let pile near far =
      hazard kind [ (near, 4.4); (far, 4.4); (far, 4.6); (near, 4.6) ]
    in
    let middle = goal.x /. 2. in
    [ pile (middle -. 0.17) (-30.); pile (middle +. 0.17) 30. ]
  in
  let through_to kind goal =
    let ground = gap kind goal and beside = place (goal.x +. 1.) goal.y in
    assert_that
      (from ~line:[ start; goal ] ground start [ goal ])
      (elements_are [ keeps ground ~room:0. (ge (module Int_ord) 1) ]);
    assert_that
      (from ~line:[ place 1. 0.; beside ] ground start [ goal ])
      (size_is 0)
  in
  List.iter
    (fun x ->
      through_to Rock (place x 9.);
      through_to Wall (place x 9.))
    [ 0.1; 0.3; 0.5; 0.7; 0.9; 1.1; 1.3; 1.5 ]

(* One of the next three, unless it is further than 9. *)
let test_joins_a_later_place _ =
  let near = [ place 0. 2.; place 0. 8.; place 0. 20. ] in
  assert_that (from [] (place 0. 0.) near) (size_is 2);
  assert_that
    (from [] (place 0. 0.)
       (List.init 5 (fun k -> place 0. (float_of_int k +. 1.))))
    (size_is 3)

(* Straight to the second place, which costs less than by the first. *)
let test_the_cheapest_first _ =
  assert_that
    (from [] (place 0. 0.) [ place 3. 4.; place 0. 8. ])
    (elements_are
       [
         elements_are [ at 0. 8. ];
         field (List.mem (place 3. 4.)) (equal_to true);
       ])

let () =
  run_test_tt_main
    ("ways round"
    >::: [
           "open ground" >:: test_straight_on_open_ground;
           "a rock" >:: test_round_a_rock;
           "a drop" >:: test_keeps_off_a_drop;
           "no way out" >:: test_no_way_out;
           "right at a rock" >:: test_from_right_at_a_rock;
           "round a line's end" >:: test_round_the_end_of_a_line;
           "just behind a line" >:: test_a_place_just_behind_a_line;
           "after the join" >:: test_the_places_after_the_join;
           "a narrow gap" >:: test_through_a_narrow_gap_on_the_line;
           "a later place" >:: test_joins_a_later_place;
           "near the line" >:: test_near_the_line;
           "the cheapest first" >:: test_the_cheapest_first;
         ])

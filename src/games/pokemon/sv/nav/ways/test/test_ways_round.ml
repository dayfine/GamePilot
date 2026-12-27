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

let from ?(off_drops = 0.) ground =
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

let keeps ground ~room:least =
  matching ~msg:"touches it" (fun way ->
      let least_met = room ground (place 0. 0. :: way) in
      if least_met >= least then Some (List.length way) else None)

let test_round_a_rock _ =
  assert_that
    (from [ rock ] (place 0. 0.) left)
    (elements_are [ keeps [ rock ] ~room:0.3 (le (module Int_ord) 5) ])

(* A drop to the right of the rock, 1.5 off it: the way goes left. *)
let test_keeps_off_a_drop _ =
  let ground = [ rock; hazard Drop [ (2.5, 0.); (2.5, 12.) ] ] in
  assert_that
    (from ~off_drops:0.8 ground (place 0.5 0.) left)
    (each (keeps ground ~room:0.3 __))

let test_no_way_out _ =
  let wall = [ (-2., -2.); (2., -2.); (2., 2.); (-2., 2.); (-2., -2.) ] in
  assert_that (from [ hazard Wall wall ] (place 0. 0.) left) is_empty

(* The middle of the player's own cell is too near to the rock, so no leg from
   there has a cost: straight on, for others to judge. *)
let test_from_right_at_a_rock _ =
  let goal = place (-2.96) 2.04 in
  assert_that
    (from [ rock ] (place 1.13 6.13) [ goal ])
    (elements_are [ equal_to [ goal ] ])

let test_joins_a_later_place _ =
  let near = [ place 0. 2.; place 0. 8.; place 0. 20. ] in
  assert_that (from [] (place 0. 0.) near) (size_is 2)

let () =
  run_test_tt_main
    ("ways round"
    >::: [
           "open ground" >:: test_straight_on_open_ground;
           "a rock" >:: test_round_a_rock;
           "a drop" >:: test_keeps_off_a_drop;
           "no way out" >:: test_no_way_out;
           "right at a rock" >:: test_from_right_at_a_rock;
           "a later place" >:: test_joins_a_later_place;
         ])

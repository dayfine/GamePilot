(* The egg hatch ride's legs on pokefirered's Four Island tiles: from the Day
   Care man to row 16's east wall, then whole laps along row 16. *)

open OUnit2
open Matchers
open Frlg_actions
module R = Daycare_step_route

let man = (16, 14)
let lap_start = (28, 16)
let total legs = List.fold_left (fun n (l : R.leg) -> n + l.tiles) 0 legs
let int = equal_to ~printer:string_of_int
let bool = equal_to ~printer:string_of_bool
let show_tile (x, y) = Printf.sprintf "(%d, %d)" x y
let tile = equal_to ~printer:show_tile
let hatch_legs = lazy (Egg_hatch_ride.legs ~max_steps:7000)

(* Each leg's end, from the man. *)
let ends legs =
  List.rev
    (snd
       (List.fold_left
          (fun (at, acc) leg ->
            let next = R.ends_at at [ leg ] in
            (next, next :: acc))
          (man, []) legs))

let suite =
  "egg_hatch_ride"
  >::: [
         ( "the man to the lap is 14 steps" >:: fun _ ->
           assert_that (total Egg_hatch_ride.man_to_lap) (int 14) );
         ( "the man to the lap ends at its start" >:: fun _ ->
           assert_that
             (R.ends_at man Egg_hatch_ride.man_to_lap)
             (tile lap_start) );
         ( "a lap is 38 steps" >:: fun _ ->
           assert_that (total Egg_hatch_ride.lap) (int 38) );
         ( "a lap's first leg ends at its far end" >:: fun _ ->
           assert_that
             (R.ends_at lap_start [ List.hd Egg_hatch_ride.lap ])
             (tile (9, 16)) );
         ( "7000 steps ride 184 whole laps" >:: fun _ ->
           assert_that (total (Lazy.force hatch_legs)) (int (14 + (38 * 184)))
         );
         ( "the default ride outlasts the slowest egg, 40 cycles" >:: fun _ ->
           let egg_cycle_steps = 256 in
           let slowest = (40 + 1) * egg_cycle_steps in
           assert_that
             (total
                (Egg_hatch_ride.legs ~max_steps:Egg_hatch_ride.default_max_steps)
             >= slowest)
             (bool true) );
         ( "the ride ends back at the lap's start" >:: fun _ ->
           assert_that (R.ends_at man (Lazy.force hatch_legs)) (tile lap_start)
         );
         ( "no leg ends on row 14" >:: fun _ ->
           assert_that
             (List.map (fun (_, y) -> y <> 14) (ends (Lazy.force hatch_legs)))
             (each (bool true)) );
         ( "every leg rides to a wall" >:: fun _ ->
           assert_that
             (List.map (fun (l : R.leg) -> l.to_wall) (Lazy.force hatch_legs))
             (each (bool true)) );
         ( "a step limit under the man's legs rides only those" >:: fun _ ->
           assert_that (total (Egg_hatch_ride.legs ~max_steps:1)) (int 14) );
       ]

let () = run_test_tt_main suite

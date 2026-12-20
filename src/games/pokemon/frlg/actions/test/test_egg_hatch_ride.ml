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
let hatch_legs = lazy (Egg_hatch_ride.legs ~max_steps:7000 ())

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
  "day_care"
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
           assert_that (total (Egg_hatch_ride.legs ~max_steps:1 ())) (int 14) );
       ]

(* The Water Labyrinth's course, from below the gentleman (14, 12), on its
   island's land (x 11 to 17 on row 13; water at x 10, x 18 and (14, 14)). *)
let below_gentleman = (14, 12)
let labyrinth = Egg_hatch_ride.water_labyrinth

let labyrinth_legs =
  lazy
    (Egg_hatch_ride.legs ~course:labyrinth
       ~max_steps:Egg_hatch_ride.water_labyrinth_max_steps ())

let labyrinth_suite =
  "water_labyrinth"
  >::: [
         ( "below the gentleman to the lap ends at row 13's east end"
         >:: fun _ ->
           assert_that
             (R.ends_at below_gentleman labyrinth.to_lap)
             (tile (17, 13)) );
         ( "a lap's first leg ends at row 13's west end" >:: fun _ ->
           assert_that
             (R.ends_at (17, 13) [ List.hd labyrinth.lap ])
             (tile (11, 13)) );
         ( "the ride passes a Togepi's 10 cycles of 255 steps" >:: fun _ ->
           assert_that
             (total (Lazy.force labyrinth_legs) >= 11 * 255)
             (bool true) );
         ( "every leg stays on row 13 once there" >:: fun _ ->
           let start = R.ends_at below_gentleman labyrinth.to_lap in
           assert_that
             (R.ends_at start (Lazy.force labyrinth_legs |> List.tl |> List.tl)
             |> snd)
             (int 13) );
       ]

let () = run_test_tt_main ("egg_hatch_ride" >::: [ suite; labyrinth_suite ])

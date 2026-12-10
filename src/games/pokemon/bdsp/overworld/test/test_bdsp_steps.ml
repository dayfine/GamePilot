(* BDSP's step rules (Bdsp_steps) on PokemonSimulation's BDSP maps, joined by
   Bdsp_world: the cases of the fork's walk rules (AutoStory/Data/
   PokemonBDSP_AutoStoryWorld.cpp) where the story walks them. *)

open OUnit2
open Matchers
open Grid_maps
open Grid_geometry
open Bdsp_overworld

let world =
  match Bdsp_world.load () with
  | Ok maps -> Bdsp_steps.world maps
  | Error e -> failwith e

(* A place by its map's name. *)
type named_place = string * Tile_pos.t

let show_named ((name, tile) : named_place) =
  name ^ " " ^ Tile_pos.to_string tile

let place ((name, tile) : named_place) : Connected_maps.place =
  { map = Option.get (Connected_maps.find world.maps name); tile }

let named (p : Connected_maps.place) : named_place =
  ((Connected_maps.map world.maps p.map).name, p.tile)

let at name x y : named_place = (name, { x; y })

(* Pressing [d] once from [from] lands on [on]. *)
let steps_to ~from d ~on =
  assert_that
    (Bdsp_steps.press world (place from) d)
    (is_some_and
       (field
          (fun (s : Connected_maps.place Grid_planning.Leg.step) ->
            named s.next)
          (equal_to ~printer:show_named on)))

(* Pressing [d] once from [from] goes nowhere. *)
let blocked ~from d =
  assert_that (Bdsp_steps.press world (place from) d) is_none

let held ~at:p d expected =
  assert_that
    (Bdsp_steps.held_at world (place p) d)
    (equal_to ~printer:string_of_bool expected)

let test_open_ground _ =
  steps_to ~from:(at "TwinleafTown" 15 12) North ~on:(at "TwinleafTown" 15 11)

let test_twinleaf_to_route_201 _ =
  steps_to ~from:(at "TwinleafTown" 15 0) North ~on:(at "Route201" 15 24)

(* The Lakefront's row is 7 down from Route 201's. *)
let test_route_201_to_lakefront _ =
  steps_to ~from:(at "Route201" 0 14) West ~on:(at "VerityLakefront" 31 21)

let test_route_201_to_sandgem _ =
  steps_to ~from:(at "Route201" 63 5) East ~on:(at "SandgemTown" 0 12)

let test_ledge_hopped _ =
  steps_to ~from:(at "Route201" 2 11) South ~on:(at "Route201" 2 13)

let test_ledge_against_its_way _ = blocked ~from:(at "Route201" 2 13) North
let test_sign _ = blocked ~from:(at "TwinleafTown" 16 15) North
let test_mom_stands _ = blocked ~from:(at "PlayerHouse1F" 7 9) North
let test_door_not_walked _ = blocked ~from:(at "TwinleafTown" 20 22) North
let test_wall_holds _ = held ~at:(at "PlayerHouse2F" 4 5) North true

(* Walked into, a door enters. *)
let test_door_does_not_hold _ = held ~at:(at "TwinleafTown" 20 22) North false

(* A person may talk or walk off. *)
let test_person_does_not_hold _ = held ~at:(at "PlayerHouse1F" 7 9) North false
let test_off_the_maps _ = held ~at:(at "PlayerHouse1F" 6 11) South false

let () =
  run_test_tt_main
    ("bdsp_steps"
    >::: [
           "a step on open ground" >:: test_open_ground;
           "north out of Twinleaf onto Route 201's foot"
           >:: test_twinleaf_to_route_201;
           "west off Route 201 onto the Verity Lakefront"
           >:: test_route_201_to_lakefront;
           "east off Route 201 into Sandgem" >:: test_route_201_to_sandgem;
           "a ledge walked its way is hopped" >:: test_ledge_hopped;
           "a ledge walked against its way stops the player"
           >:: test_ledge_against_its_way;
           "a sign stops the player" >:: test_sign;
           "Mom stands on her tile" >:: test_mom_stands;
           "a door is not walked through" >:: test_door_not_walked;
           "a wall holds the player" >:: test_wall_holds;
           "a door does not hold" >:: test_door_does_not_hold;
           "a person does not hold" >:: test_person_does_not_hold;
           "nor ground off the maps" >:: test_off_the_maps;
         ])

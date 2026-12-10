(* BDSP's step rules (Bdsp_steps) on PokemonSimulation's BDSP maps, joined by
   Bdsp_world: the cases of the fork's walk rules (AutoStory/Data/
   PokemonBDSP_AutoStoryWorld.cpp) where the story walks them. *)

open Grid_maps
open Grid_geometry
open Bdsp_overworld

let world =
  match Bdsp_world.load () with
  | Ok maps -> Bdsp_steps.world maps
  | Error e -> failwith e

let place name x y : Connected_maps.place =
  { map = Option.get (Connected_maps.find world.maps name); tile = { x; y } }

let describe = function
  | None -> "nowhere"
  | Some (s : Connected_maps.place Grid_planning.Leg.step) ->
      Printf.sprintf "%s %s" (Connected_maps.map world.maps s.next.map).name
        (Tile_pos.to_string s.next.tile)

let press ~name ~from:(map, x, y) d expectation : Table_test.case =
  {
    name;
    input = (fun () -> describe (Bdsp_steps.press world (place map x y) d));
    expectation;
  }

let held ~name ~at:(map, x, y) d expectation : Table_test.case =
  {
    name;
    input =
      (fun () -> string_of_bool (Bdsp_steps.held_at world (place map x y) d));
    expectation = string_of_bool expectation;
  }

let cases =
  [
    press ~name:"a step on open ground" ~from:("TwinleafTown", 15, 12) North
      "TwinleafTown (15, 11)";
    press ~name:"north out of Twinleaf onto Route 201's foot"
      ~from:("TwinleafTown", 15, 0) North "Route201 (15, 24)";
    press ~name:"west off Route 201 onto the Verity Lakefront, 7 rows down"
      ~from:("Route201", 0, 14) West "VerityLakefront (31, 21)";
    press ~name:"east off Route 201 into Sandgem" ~from:("Route201", 63, 5) East
      "SandgemTown (0, 12)";
    press ~name:"a ledge walked its way is hopped" ~from:("Route201", 2, 11)
      South "Route201 (2, 13)";
    press ~name:"a ledge walked against its way stops the player"
      ~from:("Route201", 2, 13) North "nowhere";
    press ~name:"a sign stops the player" ~from:("TwinleafTown", 16, 15) North
      "nowhere";
    press ~name:"Mom stands on her tile" ~from:("PlayerHouse1F", 7, 9) North
      "nowhere";
    press ~name:"a door is not walked through" ~from:("TwinleafTown", 20, 22)
      North "nowhere";
    held ~name:"a wall holds the player" ~at:("PlayerHouse2F", 4, 5) North true;
    held ~name:"a door does not: walked into, it enters"
      ~at:("TwinleafTown", 20, 22) North false;
    held ~name:"a person does not: they may talk or walk off"
      ~at:("PlayerHouse1F", 7, 9) North false;
    held ~name:"nor ground off the maps" ~at:("PlayerHouse1F", 6, 11) South
      false;
  ]

let () = Table_test.run "bdsp_steps" cases

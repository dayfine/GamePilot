(* Strength boulders and holes on Seafoam Islands 1F (pret pokefirered): the
   boulders at (22, 12) and (32, 9) block the walk until pushed, a pushed one
   stands where it went, one pushed onto a hole is gone, and a step onto a
   hole drops the player to B1F, facing south. The walks are those of
   dex_collection's 27-seafoam-1f-boulders. One fact a case. *)

open OUnit2
open Matchers
open Grid_geometry
open Grid_planning
open Frlg_overworld_fixtures
open Frlg_world
module Steps = Frlg_overworld.Frlg_steps
module Route_target = Frlg_overworld.Route_target

let maps =
  [
    "SeafoamIslands_1F";
    "SeafoamIslands_B1F";
    "SeafoamIslands_B2F";
    "SeafoamIslands_B3F";
    "SeafoamIslands_B4F";
    "Route20";
  ]

let fresh = mgba_world maps
let at w x y = place w "SeafoamIslands_1F" x y

let goal ?facing map (x, y) : Pokemon_engine.Pose.grid =
  { map; tiles = [ { x; y } ]; facing }

let is_at map (x, y) =
  equal_to ~printer:(place_text fresh) (place fresh map x y)

let direction d = equal_to ~printer:Direction.name d

(* The first boulder pushed west 1 from (23, 12), then north 4 from (21, 13)
   into the hole at (21, 8). *)
let first_west = Steps.with_boulder_pushed fresh (at fresh 23 12) West 1
let first_in = Steps.with_boulder_pushed first_west (at fresh 21 13) North 4

(* The second pushed west 2 from (33, 9), then north 1 from (30, 10) into the
   hole at (30, 8). *)
let second_west = Steps.with_boulder_pushed first_in (at fresh 33 9) West 2
let both_in = Steps.with_boulder_pushed second_west (at fresh 30 10) North 1

(* A press that takes the player to [map]'s [(x, y)], facing [d]. *)
let steps_to map xy d =
  is_some_and
    (all_of
       [
         field (fun (s : _ Leg.step) -> s.next) (is_at map xy);
         field (fun (s : _ Leg.step) -> s.facing) (direction d);
       ])

let press_case name w from d matcher =
  name >:: fun _ -> assert_that (Steps.press w from d) matcher

let presses =
  [
    press_case "the first boulder stands in the way" fresh (at fresh 22 13)
      North is_none;
    press_case "pushed west, its map tile is free" first_west (at fresh 22 13)
      North
      (steps_to "SeafoamIslands_1F" (22, 12) North);
    press_case "pushed west, it stands a tile on" first_west (at fresh 21 13)
      North is_none;
    press_case "in the hole, it is gone" first_in (at fresh 21 10) North
      (steps_to "SeafoamIslands_1F" (21, 9) North);
    press_case "a step onto the hole drops the player to B1F, facing south"
      first_in (at fresh 21 9) North
      (steps_to "SeafoamIslands_B1F" (21, 8) South);
    press_case "B1F: a hole's landing is no warp back up" fresh
      (place fresh "SeafoamIslands_B1F" 29 9)
      North
      (steps_to "SeafoamIslands_B1F" (29, 8) North);
    press_case "B2F: the landing from B1F (28, 8) is no warp" fresh
      (place fresh "SeafoamIslands_B2F" 29 9)
      North
      (steps_to "SeafoamIslands_B2F" (29, 8) North);
    press_case "B3F: a landing from B2F is no warp" fresh
      (place fresh "SeafoamIslands_B3F" 23 10)
      North
      (steps_to "SeafoamIslands_B3F" (23, 9) North);
    press_case "after a map change the fallen boulders stay gone"
      (Steps.boulders_back both_in)
      (at fresh 30 10) North
      (steps_to "SeafoamIslands_1F" (30, 9) North);
    press_case "after a map change a boulder not in a hole is back"
      (Steps.boulders_back first_west)
      (at fresh 21 13) North
      (steps_to "SeafoamIslands_1F" (21, 12) North);
  ]

(* Holding into a Strength boulder does not keep the player still: with
   Strength on, it moves. *)
let held_case name w from d expected =
  name >:: fun _ ->
  assert_that (Steps.held_at w from d)
    (equal_to ~printer:string_of_bool expected)

let holds =
  [
    held_case "a hold into the first boulder is no hold to a wall" fresh
      (at fresh 22 13) North false;
    held_case "a hold into the cave's wall is" fresh (at fresh 6 15) North true;
  ]

let kind_text : Leg.kind -> string = function
  | Walk { tiles; to_wall } ->
      Printf.sprintf "walk %d%s" tiles (if to_wall then " (to wall)" else "")
  | Face -> "face"
  | Special_step _ -> "special step"

(* A leg held [tiles] [d] (to the wall, through a warp) to [map]'s [(x, y)],
   the player then facing [d] (or [facing_after]). *)
let walks ?(to_wall = false) ?(warps = false) ?facing_after d tiles map xy =
  let facing_after = Option.value facing_after ~default:d in
  all_of
    [
      field
        (fun (l : _ Leg.t) -> l.kind)
        (equal_to ~printer:kind_text (Leg.Walk { tiles; to_wall }));
      field (fun (l : _ Leg.t) -> l.direction) (direction d);
      field
        (fun (l : _ Leg.t) -> l.warps)
        (equal_to ~printer:string_of_bool warps);
      field (fun (l : _ Leg.t) -> l.facing_after) (direction facing_after);
      field (fun (l : _ Leg.t) -> l.finish) (is_at map xy);
    ]

(* A turn on the spot at [map]'s [(x, y)] to face [d]. *)
let faces d map xy =
  all_of
    [
      field (fun (l : _ Leg.t) -> l.kind) (equal_to ~printer:kind_text Leg.Face);
      field (fun (l : _ Leg.t) -> l.facing_after) (direction d);
      field (fun (l : _ Leg.t) -> l.finish) (is_at map xy);
    ]

let plan_case name w ~from goal legs =
  name >:: fun _ ->
  assert_that
    (Route_target.plan w ~from ~facing:None goal)
    (is_ok_and_holds (elements_are legs))

let one_f = "SeafoamIslands_1F"

let plans =
  [
    plan_case "from the west entrance to behind the first boulder" fresh
      ~from:(at fresh 6 21)
      (goal ~facing:West one_f (23, 12))
      [
        walks ~to_wall:true North 6 one_f (6, 15);
        walks ~to_wall:true East 17 one_f (23, 15);
        walks North 3 one_f (23, 12);
        faces West one_f (23, 12);
      ];
    plan_case "round the pushed boulder to below it" first_west
      ~from:(at fresh 22 12)
      (goal ~facing:North one_f (21, 13))
      [
        walks South 1 one_f (22, 13);
        walks West 1 one_f (21, 13);
        faces North one_f (21, 13);
      ];
    plan_case "up the west cave to its north wall" first_in
      ~from:(at fresh 21 9)
      (goal one_f (9, 3))
      [
        walks South 6 one_f (21, 15);
        walks West 12 one_f (9, 15);
        walks ~to_wall:true North 12 one_f (9, 3);
      ];
    plan_case "to behind the second boulder" first_in ~from:(at fresh 9 3)
      (goal ~facing:West one_f (33, 9))
      [
        walks South 2 one_f (9, 5);
        walks ~to_wall:true East 17 one_f (26, 5);
        walks South 5 one_f (26, 10);
        walks East 7 one_f (33, 10);
        walks North 1 one_f (33, 9);
        faces West one_f (33, 9);
      ];
    plan_case "round it to below it" second_west ~from:(at fresh 31 9)
      (goal ~facing:North one_f (30, 10))
      [
        walks South 1 one_f (31, 10);
        walks West 1 one_f (30, 10);
        faces North one_f (30, 10);
      ];
    plan_case "down the hole to B1F" both_in ~from:(at fresh 30 9)
      (goal "SeafoamIslands_B1F" (29, 8))
      [
        walks ~warps:true ~facing_after:South North 1 "SeafoamIslands_B1F"
          (29, 8);
      ];
  ]

let () = run_test_tt_main ("seafoam_boulders" >::: presses @ holds @ plans)

(* Seafoam Islands B1F and B2F (pret pokefirered): the walks of
   frlg.legendaries' 12-seafoam-b1f-boulders and 13-seafoam-b2f-boulders, each
   planned on the world a checkpoint starts with (no boulder pushed yet), one
   walk a case. *)

open OUnit2
open Frlg_overworld_fixtures
open Frlg_world
open Seafoam_legs
module Steps = Frlg_overworld.Frlg_steps

let b1f x y = place fresh "SeafoamIslands_B1F" x y
let b2f x y = place fresh "SeafoamIslands_B2F" x y

(* 28: B1F's east boulder pushed west 2 from (31, 8) into the hole (28, 8). *)
let b1f_east_in = Steps.with_boulder_pushed fresh (b1f 31 8) West 2

(* 29: B2F's west boulder pushed east 2 from (21, 8) into the hole (24, 8). *)
let b2f_west_in = Steps.with_boulder_pushed fresh (b2f 21 8) East 2

let walks_28 =
  [
    plan_case "28: round to the east of B1F's east boulder" fresh
      ~from:(b1f 29 8)
      (target ~facing:West "SeafoamIslands_B1F" [ (31, 8) ])
      [
        walks North 1 "SeafoamIslands_B1F" (29, 7);
        walks East 2 "SeafoamIslands_B1F" (31, 7);
        walks South 1 "SeafoamIslands_B1F" (31, 8);
        faces West "SeafoamIslands_B1F" (31, 8);
      ];
    plan_case "28: up to 1F, below its west hole" b1f_east_in ~from:(b1f 29 8)
      (target ~facing:North "SeafoamIslands_1F" [ (21, 9) ])
      [
        walks North 4 "SeafoamIslands_B1F" (29, 4);
        walks ~warps:true East 2 "SeafoamIslands_1F" (31, 4);
        walks South 5 "SeafoamIslands_1F" (31, 9);
        walks ~to_wall:true West 5 "SeafoamIslands_1F" (26, 9);
        walks North 4 "SeafoamIslands_1F" (26, 5);
        walks West 17 "SeafoamIslands_1F" (9, 5);
        walks South 10 "SeafoamIslands_1F" (9, 15);
        walks East 12 "SeafoamIslands_1F" (21, 15);
        walks North 6 "SeafoamIslands_1F" (21, 9);
      ];
    plan_case "28: down the hole to B2F" (dropping fresh) ~from:(b1f 22 8)
      (target "SeafoamIslands_B2F" [ (22, 7) ])
      [
        walks ~warps:true ~facing_after:South East 1 "SeafoamIslands_B2F" (22, 7);
      ];
    plan_case "28: holes avoided, to B2F's west landing by the ladder" fresh
      ~from:(b1f 22 8)
      (target "SeafoamIslands_B2F" [ (22, 7) ])
      [
        walks North 4 "SeafoamIslands_B1F" (22, 4);
        walks ~to_wall:true West 7 "SeafoamIslands_B1F" (15, 4);
        walks ~to_wall:true South 11 "SeafoamIslands_B1F" (15, 15);
        walks West 2 "SeafoamIslands_B1F" (13, 15);
        walks South 2 "SeafoamIslands_B1F" (13, 17);
        walks West 9 "SeafoamIslands_B1F" (4, 17);
        walks ~to_wall:true North 14 "SeafoamIslands_B1F" (4, 3);
        walks ~warps:true East 3 "SeafoamIslands_B2F" (7, 4);
        walks East 15 "SeafoamIslands_B2F" (22, 4);
        walks South 3 "SeafoamIslands_B2F" (22, 7);
      ];
    plan_case "28: to the west of B1F's west boulder" (dropping b1f_east_in)
      ~from:(place fresh "SeafoamIslands_1F" 21 9)
      (target ~facing:East "SeafoamIslands_B1F" [ (21, 8) ])
      [
        walks ~warps:true ~facing_after:South North 1 "SeafoamIslands_B1F"
          (21, 8);
        faces East "SeafoamIslands_B1F" (21, 8);
      ];
  ]

let walks_29 =
  [
    plan_case "29: to the west of B2F's west boulder" fresh ~from:(b2f 22 7)
      (target ~facing:East "SeafoamIslands_B2F" [ (21, 8) ])
      [
        walks ~to_wall:true West 1 "SeafoamIslands_B2F" (21, 7);
        walks South 1 "SeafoamIslands_B2F" (21, 8);
        faces East "SeafoamIslands_B2F" (21, 8);
      ];
    plan_case "29: up to B1F's west ledge" b2f_west_in ~from:(b2f 23 8)
      (target "SeafoamIslands_B1F" [ (3, 4) ])
      [
        walks North 4 "SeafoamIslands_B2F" (23, 4);
        walks ~warps:true West 16 "SeafoamIslands_B1F" (7, 3);
        walks ~to_wall:true South 1 "SeafoamIslands_B1F" (7, 4);
        walks ~to_wall:true West 4 "SeafoamIslands_B1F" (3, 4);
      ];
    plan_case "29: down B1F's west side" b2f_west_in ~from:(b1f 3 4)
      (target "SeafoamIslands_B1F" [ (3, 12) ])
      [ walks South 8 "SeafoamIslands_B1F" (3, 12) ];
    plan_case "29: to below B1F's west rock stairs" b2f_west_in ~from:(b1f 3 12)
      (target "SeafoamIslands_B1F" [ (8, 12) ])
      [ walks East 5 "SeafoamIslands_B1F" (8, 12) ];
    plan_case "29: up to 1F, by the east hole" b2f_west_in ~from:(b1f 8 12)
      (target ~facing:North "SeafoamIslands_1F" [ (30, 9) ])
      [
        walks North 6 "SeafoamIslands_B1F" (8, 6);
        walks ~warps:true East 2 "SeafoamIslands_1F" (10, 6);
        walks ~to_wall:true East 8 "SeafoamIslands_1F" (18, 6);
        walks North 1 "SeafoamIslands_1F" (18, 5);
        walks ~to_wall:true East 8 "SeafoamIslands_1F" (26, 5);
        walks South 4 "SeafoamIslands_1F" (26, 9);
        walks East 4 "SeafoamIslands_1F" (30, 9);
        faces North "SeafoamIslands_1F" (30, 9);
      ];
    plan_case "29: down the hole to B3F" (dropping fresh) ~from:(b2f 28 8)
      (target "SeafoamIslands_B3F" [ (24, 9) ])
      [
        walks ~warps:true ~facing_after:South West 1 "SeafoamIslands_B3F" (24, 9);
      ];
    plan_case "29: to the east of B2F's east boulder" (dropping b2f_west_in)
      ~from:(place fresh "SeafoamIslands_1F" 30 9)
      (target ~facing:West "SeafoamIslands_B2F" [ (31, 8) ])
      [
        walks ~warps:true ~facing_after:South North 1 "SeafoamIslands_B1F"
          (29, 8);
        walks ~warps:true ~facing_after:South West 1 "SeafoamIslands_B2F" (29, 8);
        walks South 1 "SeafoamIslands_B2F" (29, 9);
        walks East 2 "SeafoamIslands_B2F" (31, 9);
        walks North 1 "SeafoamIslands_B2F" (31, 8);
        faces West "SeafoamIslands_B2F" (31, 8);
      ];
  ]

let () = run_test_tt_main ("seafoam_lower_floors" >::: walks_28 @ walks_29)

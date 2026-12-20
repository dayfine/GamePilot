(* Seafoam Islands B3F and B4F (pret pokefirered), their currents stopped:
   the walks of frlg.legendaries' 14-seafoam-b3f-boulders and
   15-seafoam-articuno-front, each planned on the world a checkpoint starts
   with, one walk a case. *)

open OUnit2
open Frlg_overworld_fixtures
open Frlg_world
open Seafoam_legs
module Steps = Frlg_overworld.Frlg_steps

let b3f x y = place fresh "SeafoamIslands_B3F" x y
let b4f x y = place fresh "SeafoamIslands_B4F" x y
let push w (x, y) d n = Steps.with_boulder_pushed w (b3f x y) d n

(* 30's pushes, in order: the west boulder (6, 17) south into (6, 18); the
   one at (13, 16) north 2 out of the way; (12, 16) south 1, then west 3 under
   (9, 16); (9, 16) west 1 out of the way; then (9, 17) south into (9, 18). *)
let w1 = push fresh (6, 16) South 1
let w2 = push w1 (13, 17) North 2
let w3 = push w2 (12, 15) South 1
let w4 = push w3 (13, 17) West 3
let w5 = push w4 (10, 16) West 1
let w6 = push w5 (9, 16) South 1
let b3 = "SeafoamIslands_B3F"

let walks =
  [
    plan_case "30: off the water and up onto the middle ledge" fresh
      ~from:(b3f 24 9)
      (target b3 [ (17, 7) ])
      [
        walks ~to_wall:true South 4 "SeafoamIslands_B3F" (24, 13);
        walks West 4 "SeafoamIslands_B3F" (20, 13);
        walks North 3 "SeafoamIslands_B3F" (20, 10);
        walks ~to_wall:true North 3 "SeafoamIslands_B3F" (20, 7);
        walks West 3 "SeafoamIslands_B3F" (17, 7);
      ];
    plan_case "30: to above the west boulder" fresh ~from:(b3f 21 10)
      (target ~facing:South b3 [ (6, 16) ])
      [
        walks ~to_wall:true North 3 "SeafoamIslands_B3F" (21, 7);
        walks West 4 "SeafoamIslands_B3F" (17, 7);
        walks ~to_wall:true South 9 "SeafoamIslands_B3F" (17, 16);
        walks East 3 "SeafoamIslands_B3F" (20, 16);
        walks ~to_wall:true South 3 "SeafoamIslands_B3F" (20, 19);
        walks ~to_wall:true West 12 "SeafoamIslands_B3F" (8, 19);
        walks ~to_wall:true North 3 "SeafoamIslands_B3F" (8, 16);
        walks West 2 "SeafoamIslands_B3F" (6, 16);
        faces South "SeafoamIslands_B3F" (6, 16);
      ];
    plan_case "30: below the boulder at (13, 16)" w1 ~from:(b3f 6 17)
      (target ~facing:North b3 [ (13, 17) ])
      [
        walks ~to_wall:true North 1 "SeafoamIslands_B3F" (6, 16);
        walks East 2 "SeafoamIslands_B3F" (8, 16);
        walks South 1 "SeafoamIslands_B3F" (8, 17);
        walks ~to_wall:true East 5 "SeafoamIslands_B3F" (13, 17);
        faces North "SeafoamIslands_B3F" (13, 17);
      ];
    plan_case "30: above the boulder at (12, 16)" w2 ~from:(b3f 13 15)
      (target ~facing:South b3 [ (12, 15) ])
      [
        walks ~to_wall:true West 1 "SeafoamIslands_B3F" (12, 15);
        faces South "SeafoamIslands_B3F" (12, 15);
      ];
    plan_case "30: east of it, now at (12, 17)" w3 ~from:(b3f 12 16)
      (target ~facing:West b3 [ (13, 17) ])
      [
        walks ~to_wall:true East 1 "SeafoamIslands_B3F" (13, 16);
        walks ~to_wall:true South 1 "SeafoamIslands_B3F" (13, 17);
        faces West "SeafoamIslands_B3F" (13, 17);
      ];
    plan_case "30: east of the boulder at (9, 16)" w4 ~from:(b3f 10 17)
      (target ~facing:West b3 [ (10, 16) ])
      [
        walks ~to_wall:true North 1 "SeafoamIslands_B3F" (10, 16);
        faces West "SeafoamIslands_B3F" (10, 16);
      ];
    plan_case "30: down the hole (9, 18) to B4F" (dropping w6) ~from:(b3f 9 17)
      (target "SeafoamIslands_B4F" [ (9, 17) ])
      [ walks ~warps:true South 1 "SeafoamIslands_B4F" (9, 17) ];
    plan_case "31: from the landing to below Articuno" fresh ~from:(b4f 9 17)
      (target ~facing:North "SeafoamIslands_B4F" [ (9, 3) ])
      [
        walks ~to_wall:true North 12 "SeafoamIslands_B4F" (9, 5);
        walks East 1 "SeafoamIslands_B4F" (10, 5);
        walks North 1 "SeafoamIslands_B4F" (10, 4);
        walks North 1 "SeafoamIslands_B4F" (10, 3);
        walks West 1 "SeafoamIslands_B4F" (9, 3);
        faces North "SeafoamIslands_B4F" (9, 3);
      ];
  ]

let () = run_test_tt_main ("seafoam_b3f_b4f" >::: walks)

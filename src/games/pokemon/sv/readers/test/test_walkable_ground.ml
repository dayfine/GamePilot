(* Sv_readers.Walkable_ground: five symmetric lower-half core.find@1 HSV probes
   across sunlit/shaded grass, tan trail, and cave stone, avoiding the bottom-
   right minimap symmetrically, with hazard flagging when one side drops below
   the walkable floor while the opposite side stays open. *)
open OUnit2
open Matchers
module Wg = Sv_readers.Walkable_ground

let native : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

let blob w h : Wire.Blob_find.blob =
  {
    x = 0.;
    y = 0.;
    w;
    h;
    fill = 1.;
    filter = 0;
    stray = Some 0.;
    score = None;
    overlap = None;
    ground = None;
  }

let frame probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

let test_probes_count_and_symmetry _ =
  let ps = Wg.probes ~picture:native in
  assert_that (List.length ps) (equal_to ~printer:string_of_int 10);
  let area_of id =
    match List.find_opt (fun (p : Wire.probe_spec) -> p.id = id) ps with
    | Some p -> p.box.w *. p.box.h
    | None -> assert_failure ("missing probe " ^ id)
  in
  let left_area =
    area_of "sv.walkable_ground.left_hi" +. area_of "sv.walkable_ground.left_lo"
  in
  let right_area =
    area_of "sv.walkable_ground.right_hi"
    +. area_of "sv.walkable_ground.right_lo"
  in
  assert_that left_area (float_equal ~epsilon:1e-6 right_area)

let test_balanced_floor_has_no_hazards _ =
  let m =
    frame
      [
        ("sv.walkable_ground.left_hi", Wire.Find { blobs = [ blob 500. 129. ] });
        ("sv.walkable_ground.left_lo", Wire.Find { blobs = [ blob 285. 200. ] });
        ("sv.walkable_ground.centre", Wire.Find { blobs = [ blob 400. 350. ] });
        ("sv.walkable_ground.right_hi", Wire.Find { blobs = [ blob 500. 129. ] });
        ("sv.walkable_ground.right_lo", Wire.Find { blobs = [ blob 285. 200. ] });
      ]
  in
  let r = Wg.read m in
  assert_bool "left > 0.7" (r.left > 0.7);
  assert_bool "right > 0.7" (r.right > 0.7);
  assert_that r.left_hazard (equal_to ~printer:string_of_bool false);
  assert_that r.right_hazard (equal_to ~printer:string_of_bool false)

let test_left_blocked_flags_left_hazard _ =
  let m =
    frame
      [
        ("sv.walkable_ground.left_hi", Wire.Find { blobs = [ blob 100. 100. ] });
        ("sv.walkable_ground.right_hi", Wire.Find { blobs = [ blob 600. 129. ] });
        ("sv.walkable_ground.right_lo", Wire.Find { blobs = [ blob 285. 250. ] });
      ]
  in
  let r = Wg.read m in
  assert_that r.left_hazard (equal_to ~printer:string_of_bool true);
  assert_that r.right_hazard (equal_to ~printer:string_of_bool false)

let test_right_blocked_flags_right_hazard _ =
  let m =
    frame
      [
        ("sv.walkable_ground.left_hi", Wire.Find { blobs = [ blob 600. 129. ] });
        ("sv.walkable_ground.left_lo", Wire.Find { blobs = [ blob 285. 250. ] });
        ("sv.walkable_ground.right_hi", Wire.Find { blobs = [ blob 100. 100. ] });
      ]
  in
  let r = Wg.read m in
  assert_that r.left_hazard (equal_to ~printer:string_of_bool false);
  assert_that r.right_hazard (equal_to ~printer:string_of_bool true)

let test_empty_frame_reads_zero_no_hazards _ =
  let r = Wg.read (frame []) in
  assert_that r.left (float_equal 0.);
  assert_that r.centre (float_equal 0.);
  assert_that r.right (float_equal 0.);
  assert_that r.left_hazard (equal_to ~printer:string_of_bool false);
  assert_that r.right_hazard (equal_to ~printer:string_of_bool false)

let make_gray width height f =
  let pixels =
    String.init (width * height) (fun i ->
        Char.chr (max 0 (min 255 (f (i mod width) (i / width)))))
  in
  ("sv.walkable_ground.gray", Wire.Gray_pixels { width; height; pixels })

let test_rough_right_rock_discounts_walkable_and_flags_hazard _ =
  let gray =
    make_gray 30 12 (fun x y ->
        if x >= 20 then if (x + y) mod 2 = 0 then 200 else 100 else 140)
  in
  let m =
    frame
      [
        ("sv.walkable_ground.left_hi", Wire.Find { blobs = [ blob 500. 129. ] });
        ("sv.walkable_ground.left_lo", Wire.Find { blobs = [ blob 285. 200. ] });
        ("sv.walkable_ground.centre", Wire.Find { blobs = [ blob 400. 350. ] });
        ("sv.walkable_ground.right_hi", Wire.Find { blobs = [ blob 500. 129. ] });
        ("sv.walkable_ground.right_lo", Wire.Find { blobs = [ blob 285. 200. ] });
        gray;
      ]
  in
  let r = Wg.read m in
  assert_bool "smooth left stays high" (r.left > 0.7);
  assert_bool "rough right rock discounted to zero" (r.right < 0.05);
  assert_that r.left_hazard (equal_to ~printer:string_of_bool false);
  assert_that r.right_hazard (equal_to ~printer:string_of_bool true)

let test_smooth_floor_keeps_full_walkability _ =
  let gray = make_gray 30 12 (fun x _ -> 120 + (x / 3)) in
  let m =
    frame
      [
        ("sv.walkable_ground.left_hi", Wire.Find { blobs = [ blob 500. 129. ] });
        ("sv.walkable_ground.left_lo", Wire.Find { blobs = [ blob 285. 200. ] });
        ("sv.walkable_ground.right_hi", Wire.Find { blobs = [ blob 500. 129. ] });
        ("sv.walkable_ground.right_lo", Wire.Find { blobs = [ blob 285. 200. ] });
        gray;
      ]
  in
  let r = Wg.read m in
  assert_bool "left > 0.7" (r.left > 0.7);
  assert_bool "right > 0.7" (r.right > 0.7);
  assert_that r.left_hazard (equal_to ~printer:string_of_bool false);
  assert_that r.right_hazard (equal_to ~printer:string_of_bool false)

let test_disconnected_distant_island_excluded _ =
  (* Left side has a smooth island cut off from the player's feet by a rough
     cliff seam at x=12..16; BFS from feet must exclude the left island and
     flag left_hazard = true. *)
  let gray =
    make_gray 40 20 (fun x y ->
        if x >= 11 && x <= 15 then if (x + y) mod 2 = 0 then 210 else 90
        else 140)
  in
  let m =
    frame
      [
        ("sv.walkable_ground.left_hi", Wire.Find { blobs = [ blob 500. 129. ] });
        ("sv.walkable_ground.centre", Wire.Find { blobs = [ blob 400. 350. ] });
        ("sv.walkable_ground.right_hi", Wire.Find { blobs = [ blob 500. 129. ] });
        gray;
      ]
  in
  let r = Wg.read m in
  assert_that (r.left < 0.05) (equal_to ~printer:string_of_bool true);
  assert_that (r.right > 0.7) (equal_to ~printer:string_of_bool true);
  assert_that r.left_hazard (equal_to ~printer:string_of_bool true);
  assert_that r.right_hazard (equal_to ~printer:string_of_bool false)

let () =
  run_test_tt_main
    ("sv walkable_ground"
    >::: [
           "five symmetric probes plus anchor and gray"
           >:: test_probes_count_and_symmetry;
           "balanced floor has no hazards"
           >:: test_balanced_floor_has_no_hazards;
           "left blocked flags left hazard"
           >:: test_left_blocked_flags_left_hazard;
           "right blocked flags right hazard"
           >:: test_right_blocked_flags_right_hazard;
           "empty frame reads zero with no hazards"
           >:: test_empty_frame_reads_zero_no_hazards;
           "rough right rock discounts walkable and flags hazard"
           >:: test_rough_right_rock_discounts_walkable_and_flags_hazard;
           "smooth floor keeps full walkability"
           >:: test_smooth_floor_keeps_full_walkability;
           "disconnected distant island excluded"
           >:: test_disconnected_distant_island_excluded;
         ])

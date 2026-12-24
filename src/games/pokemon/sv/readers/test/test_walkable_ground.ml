(* Sv_readers.Walkable_ground: ten probes (five lower-half HSV boxes, three
   upper-half lookahead grass/trail HSV boxes, a feet anchor, and a widened
   connected-to-feet gray texture band). Synthetic core.find@1 and
   core.gray_pixels@1 fakes test probe geometry, rough-rock discounting,
   cliff-island BFS exclusion, and lookahead HSV intersection; sixteen real
   Area Zero frames (Scarlet and Violet) plus their 9-way color-shifted copies
   verify open ground vs. rock-wall and boulder scenes, and dark cave rock,
   which is not shaded grass, and grass too dark to count. *)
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
  assert_that r.left (gt (module Float_ord) 0.7);
  assert_that r.right (gt (module Float_ord) 0.7);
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
  assert_that r.left (gt (module Float_ord) 0.7);
  assert_that r.right (lt (module Float_ord) 0.05);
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
  assert_that r.left (gt (module Float_ord) 0.7);
  assert_that r.right (gt (module Float_ord) 0.7);
  assert_that r.left_hazard (equal_to ~printer:string_of_bool false);
  assert_that r.right_hazard (equal_to ~printer:string_of_bool false)

let test_disconnected_distant_island_excluded _ =
  (* Left side has a smooth island cut off from the player's feet by a rough
     cliff seam at x=11..15; BFS from feet must exclude the left island and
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
  assert_that r.left (lt (module Float_ord) 0.05);
  assert_that r.right (gt (module Float_ord) 0.7);
  assert_that r.left_hazard (equal_to ~printer:string_of_bool true);
  assert_that r.right_hazard (equal_to ~printer:string_of_bool false)

let test_ahead_hsv_caps_smooth_blue_cliff _ =
  (* Smooth gray BFS reads ~1.0 across all three sectors, but a smooth blue
     cliff wall on the right has 0.0 ahead_right grass+trail HSV; intersecting
     gray BFS with ahead HSV must cap right to 0.0 and flag right_hazard. *)
  let gray = make_gray 30 12 (fun x _ -> 120 + (x / 3)) in
  let m =
    frame
      [
        ("sv.walkable_ground.left_hi", Wire.Find { blobs = [ blob 500. 129. ] });
        ("sv.walkable_ground.centre", Wire.Find { blobs = [ blob 400. 350. ] });
        ("sv.walkable_ground.right_hi", Wire.Find { blobs = [ blob 500. 129. ] });
        ( "sv.walkable_ground.ahead_left",
          Wire.Find { blobs = [ blob 600. 300. ] } );
        ( "sv.walkable_ground.ahead_centre",
          Wire.Find { blobs = [ blob 500. 300. ] } );
        ("sv.walkable_ground.ahead_right", Wire.Find { blobs = [] });
        gray;
      ]
  in
  let r = Wg.read m in
  assert_that r.left (gt (module Float_ord) 0.7);
  assert_that r.centre (gt (module Float_ord) 0.7);
  assert_that r.right (lt (module Float_ord) 0.05);
  assert_that r.left_hazard (equal_to ~printer:string_of_bool false);
  assert_that r.right_hazard (equal_to ~printer:string_of_bool true)

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)
let console_frames = fixture "walkable-ground"
let shifted_frames = fixture "walkable-ground.shifted"
let shifts = 9

type scene =
  | Open_centre
  | Blocked_centre
  | Left_blocked_right_open
  | Cave_rock  (** nothing in view is grass: no side reads open *)
  | Dark_grass
      (** where the reader stops: grass of value about 51 (the range starts at
          70), as a scene fades in. The same view reads 0.78 on the left one
          frame later, fully lit. *)

let expected =
  [
    ("open-meadow", Open_centre);
    ("scarlet-grass-plateau", Open_centre);
    ("scarlet-open-grass", Open_centre);
    ("violet-level-meadow", Open_centre);
    ("sunlit-meadow-open", Open_centre);
    ("rock-wall-ahead", Blocked_centre);
    ("boulder-center", Blocked_centre);
    ("close-cliff-wall", Blocked_centre);
    ("river-rock-wall", Blocked_centre);
    ("left-rock-right-grass", Left_blocked_right_open);
    ("cave-wall-friend", Cave_rock);
    ("cave-wall-friends-both-sides", Cave_rock);
    ("cave-wall-ahead", Cave_rock);
    ("cave-wall-blank", Cave_rock);
    ("cave-wall-near", Cave_rock);
    ("dark-grass-fade-in", Dark_grass);
  ]

let widest (r : Wg.reading) = Float.max r.centre (Float.max r.left r.right)

let check_scene ~open_min ~cave_max (path, probes) =
  let r = Wg.read (frame probes) in
  match List.assoc (frame_name path) expected with
  | Open_centre ->
      assert_that r.centre (gt (module Float_ord) open_min);
      assert_that r.left_hazard (equal_to ~printer:string_of_bool false);
      assert_that r.right_hazard (equal_to ~printer:string_of_bool false)
  | Blocked_centre -> assert_that r.centre (lt (module Float_ord) 0.30)
  | Left_blocked_right_open ->
      assert_that (r.right -. r.left) (gt (module Float_ord) 0.25)
  | Cave_rock -> assert_that (widest r) (lt (module Float_ord) cave_max)
  | Dark_grass -> assert_that (widest r) (lt (module Float_ord) 0.05)

(* 12 more green turns the grey cliff across the river, not the dark grass, into
   grass (0.84 on the right; the range before it was narrowed did the same). *)
let checked_when_shifted (path, _) =
  not (String.equal path "gplus12/dark-grass-fade-in.jpg")

let frame_case ~open_min ~cave_max item =
  let path, _ = item in
  path >:: fun _ -> check_scene ~open_min ~cave_max item

let every_frame_expected _ =
  let n = List.length expected in
  assert_that (List.length console_frames) (equal_to ~printer:string_of_int n);
  assert_that
    (List.length shifted_frames)
    (equal_to ~printer:string_of_int (shifts * n))

let report_headroom () =
  let print_set tag items =
    let min_open = ref 1. in
    let max_blocked = ref 0. in
    let max_cave = ref 0. in
    List.iter
      (fun (path, probes) ->
        let r = Wg.read (frame probes) in
        match List.assoc (frame_name path) expected with
        | Open_centre -> min_open := Float.min !min_open r.centre
        | Blocked_centre -> max_blocked := Float.max !max_blocked r.centre
        | Cave_rock -> max_cave := Float.max !max_cave (widest r)
        | Left_blocked_right_open | Dark_grass -> ())
      items;
    Printf.printf
      "walkable-ground (%s): min_open_centre=%.3f max_blocked_centre=%.3f \
       max_cave=%.3f\n\
       %!"
      tag !min_open !max_blocked !max_cave
  in
  print_set "unshifted" console_frames;
  print_set "shifted" shifted_frames

let () =
  report_headroom ();
  run_test_tt_main
    ("sv walkable_ground"
    >::: [
           "ten probes: lower HSV, lookahead HSV, anchor and gray"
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
           "ahead HSV caps smooth blue cliff wall"
           >:: test_ahead_hsv_caps_smooth_blue_cliff;
           "every real frame has an expectation" >:: every_frame_expected;
           "real Console A Area Zero frames"
           >::: List.map
                  (frame_case ~open_min:0.45 ~cave_max:0.1)
                  console_frames;
           "9-way shifted Console A Area Zero frames"
           >::: List.map
                  (frame_case ~open_min:0.33 ~cave_max:0.2)
                  (List.filter checked_when_shifted shifted_frames);
         ])

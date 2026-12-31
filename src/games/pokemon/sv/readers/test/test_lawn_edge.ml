(* Sv_readers.Lawn_edge on real pictures of Area Zero's lawn between a river, a
   cliff, boulders and trees, against where its end was marked by hand; then on
   three of them with their colours shifted nine ways; and which gap in the lawn
   ends it. *)
open OUnit2
open Matchers
open Sv_readers

(* The rows of the 1920x1080 frame the lawn ends at, every 8 degrees from 30
   left of the camera; [None]: hidden or not sure. *)
let expected =
  [
    ( "river-beyond-boulders-ahead",
      [
        Some 342;
        Some 274;
        Some 236;
        Some 232;
        Some 236;
        Some 208;
        Some 206;
        Some 232;
        Some 236;
      ] );
    ( "river-behind-near-boulder",
      [
        None;
        None;
        None;
        Some 274;
        Some 222;
        Some 170;
        Some 132;
        Some 110;
        Some 158;
      ] );
    ( "braviary-at-the-end",
      [
        Some 320;
        Some 328;
        Some 312;
        Some 272;
        Some 226;
        Some 234;
        Some 378;
        Some 410;
        Some 438;
      ] );
    ( "tree-left-cliff-right",
      [
        Some 548;
        Some 442;
        Some 304;
        Some 220;
        Some 184;
        Some 294;
        Some 378;
        Some 400;
        Some 536;
      ] );
    ( "wall-ahead-river-left",
      [
        Some 334;
        Some 296;
        Some 250;
        Some 224;
        Some 196;
        Some 186;
        Some 190;
        Some 302;
        Some 366;
      ] );
    ( "river-left-boulder-ahead",
      [
        Some 356;
        Some 292;
        Some 202;
        Some 266;
        Some 270;
        Some 254;
        Some 238;
        Some 270;
        Some 302;
      ] );
    ( "sunlit-corner-left",
      [
        Some 650;
        Some 396;
        Some 264;
        Some 226;
        Some 342;
        Some 384;
        Some 448;
        Some 448;
        Some 480;
      ] );
    ( "cliff-close-on-the-right",
      [
        Some 570;
        Some 528;
        Some 348;
        Some 300;
        Some 270;
        Some 228;
        Some 200;
        Some 486;
        Some 708;
      ] );
    ( "sun-and-shade-at-the-bend",
      [
        Some 634;
        Some 522;
        None;
        Some 280;
        Some 270;
        Some 258;
        Some 244;
        Some 222;
        Some 208;
      ] );
    ( "venomoth-over-the-end",
      [
        Some 220;
        Some 152;
        Some 124;
        Some 128;
        Some 104;
        Some 86;
        Some 168;
        Some 168;
        Some 114;
      ] );
    ( "tree-close-on-the-left",
      [
        Some 822;
        Some 610;
        Some 358;
        Some 240;
        Some 188;
        Some 150;
        Some 326;
        Some 410;
        Some 516;
      ] );
    ( "venomoth-right-end-far",
      [
        Some 366;
        Some 292;
        Some 228;
        Some 190;
        Some 182;
        Some 182;
        Some 164;
        Some 160;
        Some 164;
      ] );
    ( "tree-over-the-end",
      [
        Some 418;
        Some 376;
        Some 334;
        Some 270;
        Some 228;
        Some 196;
        Some 376;
        Some 460;
        Some 566;
      ] );
    ( "rocks-right-running-aside",
      [
        Some 428;
        Some 332;
        Some 280;
        Some 226;
        Some 206;
        Some 194;
        Some 206;
        Some 310;
        Some 342;
      ] );
    ( "boulder-left-river-ahead",
      [
        Some 438;
        Some 378;
        Some 280;
        Some 200;
        Some 152;
        Some 132;
        Some 168;
        Some 290;
        Some 332;
      ] );
  ]

let first_mark = -30.
let marks_apart = 8.

(* Off by this much, 60 rows, the end of a lawn 3 s ahead is off by about half a
   second of running. *)
let near_px = 60.
let shifts = 9
let shifted_ones = 3

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let pictures = fixture "lawn-edge"
let shifted = fixture "lawn-edge.shifted"
let name_of path = Filename.remove_extension (Filename.basename path)

(* A picture has no camera to measure ground with: a tall gap ends the lawn. *)
let ends_at ~foot ~again = foot -. again >= 80.

let read ?(ends_at = ends_at) probes =
  Lawn_edge.read ~ends_at { seq = 1; t_ms = 0.; probes }

let end_at edges degrees =
  let is_there (e : Lawn_edge.edge) = e.degrees_right = degrees in
  Option.map (fun (e : Lawn_edge.edge) -> e.row) (List.find_opt is_there edges)

(* How many of the marks the reader comes near, and how many there are. *)
let near_marks (path, probes) =
  let edges = Option.value (read probes) ~default:[] in
  let is_near i row =
    let degrees = first_mark +. (marks_apart *. Float.of_int i) in
    match end_at edges degrees with
    | Some found -> Float.abs (found -. Float.of_int row) <= near_px
    | None -> false
  in
  let marks = List.assoc (name_of path) expected in
  let near = List.mapi (fun i m -> Option.map (is_near i) m) marks in
  let near = List.filter_map Fun.id near in
  (List.length (List.filter Fun.id near), List.length near)

let test_picture picture =
  fst picture >:: fun _ ->
  let near, all = near_marks picture in
  assert_that (2 * near) (ge (module Int_ord) all)

(* A picture made up of lawn, and of [other] where [is_other] by row. *)
let lawn : Wire.rgb = { r = 40.; g = 120.; b = 50. }
let shade : Wire.rgb = { r = 8.; g = 60.; b = 40. }
let rock : Wire.rgb = { r = 90.; g = 95.; b = 110. }

let made_up ?(other = rock) is_other =
  let value (probe : Wire.probe_spec) =
    let row = (probe.box.y +. (probe.box.h /. 2.)) *. 1080. in
    let mean = if is_other row then other else lawn in
    let stddev : Wire.rgb = { r = 2.; g = 2.; b = 2. } in
    (probe.id, Wire.Color_stats { mean; stddev })
  in
  List.map value (Lawn_edge.probes ~picture:{ x = 0.; y = 0.; w = 1.; h = 1. })

let rows ?ends_at probes =
  Option.map
    (List.map (fun (e : Lawn_edge.edge) -> e.row))
    (read ?ends_at probes)

let columns = 18
let every_column row = is_some_and (equal_to (List.init columns (fun _ -> row)))

let test_ends_where_rock_begins _ =
  assert_that (rows (made_up (fun row -> row < 300.))) (every_column 304.);
  assert_that (rows (made_up (fun _ -> false))) (every_column 0.)

let test_shade_is_lawn _ =
  assert_that
    (rows (made_up ~other:shade (fun row -> row < 300.)))
    (every_column 0.)

let bar = made_up (fun row -> row > 200. && row < 300.)

let test_a_gap_ends_it_or_not _ =
  assert_that (rows bar) (every_column 304.);
  assert_that
    (rows ~ends_at:(fun ~foot:_ ~again:_ -> false) bar)
    (every_column 0.)

let test_starts_on_no_lawn _ =
  let probes = made_up (fun row -> row > 300. && row < 850.) in
  assert_that (rows probes) (is_some_and (equal_to []))

let test_box_missing _ = assert_that (rows (List.tl bar)) is_none

let test_every_picture _ =
  assert_that (List.length pictures) (equal_to (List.length expected));
  assert_that (List.length shifted) (equal_to (shifts * shifted_ones))

let total of_pictures =
  let add (near, all) picture =
    let n, a = near_marks picture in
    (near + n, all + a)
  in
  List.fold_left add (0, 0) of_pictures

let share (near, all) = 100 * near / all
let least_share = 75

(* The three shifted pictures are harder: 74 as they were taken. *)
let least_shifted_share = 65
let near_share = share (total pictures)
let shifted_share = share (total shifted)

let test_most_marks _ =
  assert_that near_share (ge (module Int_ord) least_share);
  assert_that shifted_share (ge (module Int_ord) least_shifted_share)

let () =
  Printf.printf
    "lawn-edge: within %.0f rows of the mark in %d%% of the marks (%d%% held), \
     %d%% with shifted colours (%d%% held)\n\
     %!"
    near_px near_share least_share shifted_share least_shifted_share;
  run_test_tt_main
    ("sv lawn_edge"
    >::: [
           "every picture is there" >:: test_every_picture;
           "pictures" >::: List.map test_picture pictures;
           "most marks are met" >:: test_most_marks;
           "it ends where rock begins" >:: test_ends_where_rock_begins;
           "shade is lawn" >:: test_shade_is_lawn;
           "a gap ends it or not" >:: test_a_gap_ends_it_or_not;
           "a column that starts on no lawn" >:: test_starts_on_no_lawn;
           "a box is missing" >:: test_box_missing;
         ])

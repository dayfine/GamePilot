(* Sv_readers.Item_beam over real frames of console A's Scarlet in Area Zero
   (2026-12-15, 1080p, JPEG quality 75): fourteen spot frames with a near beam
   (by the waypoint's rock and the big tree, some with the beam over or behind
   the minimap, one close enough to fill a fifth of the frame), two hand-drive
   frames with a far beam the reader does not read, and fourteen with no beam
   (companions in red and orange, the player's pack, the overworld, a sliver of
   beam cut by the frame's side); each also shifted nine ways as another
   capture card might show them. And scenes/overworld's Area Zero overworld
   frames, the overworld-Pokémon frames, and hand-made blobs for the rule. *)
open OUnit2
open Matchers
module Item_beam = Sv_readers.Item_beam

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)
let frames = fixture "item-beam"
let shifted = fixture "item-beam.shifted"
let others = fixture "item-beam.others"
let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

(* The foot of the nearest beam, in pixels of the 1920x1080 frame; [None] for
   a frame where none is read. *)
let expected =
  [
    ("beam-after", Some (1356., 604.));
    ("beam-h0-over-minimap", Some (1512., 911.));
    ("beam-h1", Some (1404., 531.));
    ("beam-h2", Some (1089., 426.));
    ("beam-h3", Some (727., 584.));
    ("beam-h4", Some (428., 753.));
    ("beam-h5-near", Some (403., 1064.));
    ("beam-h7-at-bottom", Some (1440., 1080.));
    ("beam-h8", Some (1509., 649.));
    ("beam-l0-behind-minimap", Some (1784., 502.));
    ("beam-l1", Some (1282., 576.));
    ("beam-l2", Some (839., 761.));
    ("beam-l3", Some (304., 796.));
    ("beam-l5-close", Some (313., 682.));
    ("far-drive-152507", None);
    ("far-drive-158208", None);
    (* Known false reads: Arven's red legs in full sun. *)
    ("none-arven-disc", Some (482., 1021.));
    ("none-arven-shorts", Some (1642., 661.));
    ("none-arven-close", None);
    ("none-arven-far", None);
    ("none-companions", None);
    ("none-l6", None);
    ("none-l7", None);
    ("none-overworld-drive", None);
    ("none-nemona-legs", None);
    ("none-nemona-right", None);
    ("none-nemona-rock", None);
    ("none-pack-drive", None);
    ("none-penny-cliff", None);
    ("none-seg", None);
  ]

(* Known false reads among the other readers' frames: the alert mark's burst
   and Nemona, in 640-wide run frames scaled up. *)
let others_read =
  [ "alert-run-burst-largest"; "alert-run-burst-on-cliff"; "none-run-nemona" ]

let near = 4.
let shifts = 9

let nearest probes =
  match Item_beam.beams (measurements probes) with
  | [] -> None
  | b :: _ -> Some (b.foot_x, b.foot_y)

let point_text = function
  | Some (x, y) -> Printf.sprintf "%.0f,%.0f" x y
  | None -> "none"

let close_to want got =
  match (want, got) with
  | None, None -> true
  | Some (wx, wy), Some (gx, gy) ->
      Float.abs (wx -. gx) <= near && Float.abs (wy -. gy) <= near
  | _ -> false

let frame_case (path, probes) =
  path >:: fun _ ->
  let want = List.assoc (frame_name path) expected in
  let got = nearest probes in
  assert_bool
    (Printf.sprintf "%s: beam at %s, expected %s" path (point_text got)
       (point_text want))
    (close_to want got)

let every_frame_expected _ =
  assert_that (List.length frames)
    (equal_to ~printer:string_of_int (List.length expected));
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (shifts * List.length expected))

let starts_with prefix (path, _) = String.starts_with ~prefix (frame_name path)

let read_count frames =
  List.length (List.filter (fun (_, p) -> nearest p <> None) frames)

(* Over the nine colour shifts the reader keeps 109 of the 126 near beams
   (a hue shift, green plus 12, costs the most: 7 of 14 kept) and reads 20 of
   the 126 frames without one (green minus 12 the most: 7 of 14). The floors
   below are those counts: a change that loses headroom fails here. *)
let shifted_beams_kept _ =
  let beams = List.filter (starts_with "beam-") shifted in
  assert_bool
    (Printf.sprintf "%d of %d shifted beams read" (read_count beams)
       (List.length beams))
    (read_count beams >= 109)

let shifted_false_reads _ =
  let none = List.filter (starts_with "none-") shifted in
  assert_bool
    (Printf.sprintf "%d of %d shifted frames without a beam read one"
       (read_count none) (List.length none))
    (read_count none <= 20)

let other_case (path, probes) =
  path >:: fun _ ->
  let want = List.mem (frame_name path) others_read in
  assert_that (nearest probes <> None) (equal_to ~printer:string_of_bool want)

let blob ?(fill = 0.4) (x, y) (w, h) : Wire.Blob_find.blob =
  {
    filter = 0;
    x;
    y;
    w;
    h;
    fill;
    stray = None;
    score = None;
    overlap = None;
    ground = None;
  }

let read blobs =
  Item_beam.beams (measurements [ ("sv.item_beam", Wire.Find { blobs }) ])

let count blobs = List.length (read blobs)
let one = equal_to ~printer:string_of_int 1
let none = equal_to ~printer:string_of_int 0

(* h3's beam as the daemon cut it: three pieces down one slanted line. *)
let pieces =
  [
    blob (712., 341.) (25., 114.);
    blob (717., 466.) (14., 120.);
    blob (720., 560.) (12., 30.);
  ]

let pieces_join _ =
  match read pieces with
  | [ b ] ->
      assert_that b.height (equal_to ~printer:string_of_float 249.);
      assert_that (b.foot_x, b.foot_y) (equal_to (726., 590.))
  | l ->
      assert_failure (Printf.sprintf "%d beams, expected one" (List.length l))

let one_piece_is_short _ = assert_that (count [ List.nth pieces 2 ]) none

let a_gap_splits _ =
  assert_that
    (count
       [
         blob ~fill:0.8 (712., 341.) (14., 70.);
         blob ~fill:0.8 (714., 436.) (14., 70.);
       ])
    none;
  assert_that
    (count
       [
         blob ~fill:0.8 (712., 341.) (14., 70.);
         blob ~fill:0.8 (714., 426.) (14., 70.);
       ])
    one

let hud_blob_is_not _ =
  assert_that (count [ blob ~fill:0.9 (1768., 764.) (97., 79.) ]) none

let sparse_is_not _ =
  assert_that (count [ blob ~fill:0.05 (500., 300.) (14., 200.) ]) none

let cut_by_the_side_is_not _ =
  assert_that (count [ blob (1890., 300.) (30., 150.) ]) none;
  assert_that (count [ blob (0., 300.) (20., 150.) ]) none

let tallest_first _ =
  let far = blob ~fill:0.9 (300., 250.) (14., 90.)
  and near = blob ~fill:0.9 (900., 200.) (14., 200.) in
  let heights =
    List.map (fun (b : Item_beam.beam) -> b.height) (read [ far; near ])
  in
  assert_that heights (equal_to [ 200.; 90. ])

let no_probe _ =
  assert_that (List.length (Item_beam.beams (measurements []))) none

let a_beam_is_read _ =
  assert_that (count [ blob ~fill:0.9 (900., 200.) (14., 200.) ]) one

let () =
  run_test_tt_main
    ("item_beam"
    >::: [
           "every frame has an expectation" >:: every_frame_expected;
           "frames" >::: List.map frame_case frames;
           "shifted frames keep the beams" >:: shifted_beams_kept;
           "shifted frames without a beam" >:: shifted_false_reads;
           "other readers' frames" >::: List.map other_case others;
           "a thin tall streak is a beam" >:: a_beam_is_read;
           "pieces down one line join" >:: pieces_join;
           "one short piece is not a beam" >:: one_piece_is_short;
           "pieces 20 pixels apart join, 25 apart do not" >:: a_gap_splits;
           "the minimap's HUD blob is not a piece" >:: hud_blob_is_not;
           "a sparse streak is not a beam" >:: sparse_is_not;
           "a beam the frame's side cuts is not read" >:: cut_by_the_side_is_not;
           "beams are listed tallest first" >:: tallest_first;
           "no probe, no beam" >:: no_probe;
         ])

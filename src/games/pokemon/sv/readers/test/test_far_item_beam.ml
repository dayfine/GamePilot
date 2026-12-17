(* Sv_readers.Far_item_beam over real frames of console A's Scarlet walking to
   Area Zero's rock spot (2026-12-16, runs 99.47 to 99.54; 99.47's frames are
   1080p, the others 960x540 as the run recorder keeps them, JPEG): twelve
   with a far beam 24 to 72 pixels tall, a hand-drive frame with one by the
   grey rock (beam-hand-r1), two with one beside the waypoint's rock (little
   grass around it, read by its bright core), and twelve with none (the companions'
   hands, the player's glove and pack, the alert mark, Girafarig, the fence,
   pink Pokémon); each also shifted nine ways as another capture card might
   show them. The frame name holds the run (47_5: 99.47 testing-5) and the
   frame's number.

   Over 17033 frames of those runs (a script mirroring the probe and this
   rule) the reader read 130 of the 152 frames where a far beam shows (85%;
   the example 99.54 walk 28 of 35, at 29.4 to 36.4 s of to_rock_spot) and
   about 35 frames with none (0.2%): gloves and hands, the alert mark, pink
   Pokémon. *)
open OUnit2
open Matchers
module Far_item_beam = Sv_readers.Far_item_beam

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)
let frames = fixture "far-item-beam"
let shifted = fixture "far-item-beam.shifted"
let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

(* The foot of the tallest far beam, in pixels of the 1920x1080 frame. *)
let expected =
  [
    ("beam-47_5-588", Some (319., 724.));
    ("beam-47_5-593", Some (243., 734.));
    ("beam-48_1-470", Some (565., 810.));
    ("beam-48_1-473", Some (493., 830.));
    ("beam-48_6-605", Some (827., 704.));
    ("beam-50_2-640", Some (823., 704.));
    ("beam-54_1-461", Some (635., 812.));
    ("beam-54_1-470", Some (875., 752.));
    ("beam-54_1-476", Some (1066., 704.));
    ("beam-54_1-484", Some (986., 726.));
    ("beam-54_1-493", Some (734., 764.));
    ("beam-54_1-497", Some (580., 816.));
    ("beam-hand-r1", Some (1375., 242.));
    ("beam-rock-51_2-488", Some (507., 774.));
    ("beam-rock-54_1-488", Some (884., 744.));
    ("none-47_1-539", None);
    ("none-47_5-195", None);
    ("none-47_6-169", None);
    ("none-47_6-241", None);
    ("none-48_1-433", None);
    ("none-50_2-554", None);
    (* A known false read: the player's red glove against the grass. *)
    ("none-51_3-350", Some (879., 810.));
    ("none-52_2-310", None);
    ("none-52_2-711", None);
    ("none-53_3-289", None);
    ("none-54_1-200", None);
    ("none-54_1-464", None);
  ]

let near = 4.
let shifts = 9

let tallest probes =
  match Far_item_beam.beams (measurements probes) with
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
  let got = tallest probes in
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
  List.length (List.filter (fun (_, p) -> tallest p <> None) frames)

(* Over the nine colour shifts the reader keeps 65 of the 135 far beams: the
   core's value floor (240) and saturation ceiling (50) leave little room,
   so a darker or more saturated capture loses most far beams. It reads 5 of
   the 108 shifted frames without one (the glove frame's shifts). The floors
   below are those counts: a change that loses headroom fails here. *)
let shifted_beams_kept _ =
  let beams = List.filter (starts_with "beam-") shifted in
  assert_bool
    (Printf.sprintf "%d of %d shifted beams read" (read_count beams)
       (List.length beams))
    (read_count beams >= 65)

let shifted_false_reads _ =
  let none = List.filter (starts_with "none-") shifted in
  assert_bool
    (Printf.sprintf "%d of %d shifted frames without a beam read one"
       (read_count none) (List.length none))
    (read_count none <= 5)

let blob ?(filter = 0) ?(fill = 0.5) ?(ground = 0.6) (x, y) (w, h) :
    Wire.Blob_find.blob =
  {
    filter;
    x;
    y;
    w;
    h;
    fill;
    stray = None;
    score = None;
    overlap = None;
    ground = Some ground;
  }

let read blobs =
  Far_item_beam.beams
    (measurements [ ("sv.far_item_beam", Wire.Find { blobs }) ])

let count blobs = List.length (read blobs)
let one = equal_to ~printer:string_of_int 1
let none = equal_to ~printer:string_of_int 0

(* 54_1-476's beam as the daemon cut it: core over edge, down one line. *)
let pieces =
  [ blob (1062., 666.) (8., 26.); blob ~filter:2 (1062., 694.) (8., 10.) ]

let pieces_join _ =
  match read pieces with
  | [ b ] ->
      assert_that b.height (equal_to ~printer:string_of_float 38.);
      assert_that (b.foot_x, b.foot_y) (equal_to (1066., 704.))
  | l ->
      assert_failure (Printf.sprintf "%d beams, expected one" (List.length l))

let no_grass_is_not _ =
  assert_that
    (count
       (List.map
          (fun (b : Wire.Blob_find.blob) -> { b with ground = Some 0.1 })
          pieces))
    none

let all_edge_is_not _ =
  assert_that
    (count
       [
         blob ~filter:2 (700., 500.) (6., 30.);
         blob ~filter:3 (700., 532.) (6., 20.);
       ])
    none

let short_is_not _ = assert_that (count [ blob (700., 500.) (6., 20.) ]) none
let wide_is_not _ = assert_that (count [ blob (700., 500.) (16., 30.) ]) none

let glove_is_not _ =
  assert_that
    (count [ blob ~filter:2 ~ground:0.38 (950., 760.) (8., 30.) ])
    none

let minimap_is_not _ = assert_that (count [ blob (1700., 800.) (6., 40.) ]) none

let no_probe _ =
  assert_that (List.length (Far_item_beam.beams (measurements []))) none

let a_beam_is_read _ = assert_that (count pieces) one

let () =
  run_test_tt_main
    ("far_item_beam"
    >::: [
           "every frame has an expectation" >:: every_frame_expected;
           "frames" >::: List.map frame_case frames;
           "shifted frames keep the beams" >:: shifted_beams_kept;
           "shifted frames without a beam" >:: shifted_false_reads;
           "a thin pillar on grass is a beam" >:: a_beam_is_read;
           "core and edge pieces join" >:: pieces_join;
           "a pillar with no grass around is not" >:: no_grass_is_not;
           "a pillar all edge (the alert mark) is not" >:: all_edge_is_not;
           "a short pillar is not" >:: short_is_not;
           "a wide pillar is not" >:: wide_is_not;
           "an edge-only pillar in front of the player is not" >:: glove_is_not;
           "nothing is read on the minimap" >:: minimap_is_not;
           "no probe, no beam" >:: no_probe;
         ])

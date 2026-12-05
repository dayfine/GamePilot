(* Map_region on console A's map frames (Violet, English, 2026-12-05,
   images/map-region): right after R into Paldea (the grey crater) and into
   Kitakami (the Crystal Pool), Blueberry's map, and Kitakami's map at Mossui
   Town with a fly prompt, which shows none of the anchors. Each frame with its
   colours shifted as another capture card might show it
   (fixtures/map-region.shifted.probes.jsonl, regen_fixture.sh), named
   <shift>/<frame>, reads as the frame itself. *)

open OUnit2
open Matchers
open Sv_readers

type region = Map_region.t = Paldea | Kitakami | Blueberry [@@deriving show]

let show_read = [%show: region option]

let read (probes : (string * Wire.probe_result) list) =
  Map_region.read { seq = 1; t_ms = 0.; probes }

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)

let expected =
  [
    ("paldea-anchor", Some Paldea);
    ("kitakami-anchor", Some Kitakami);
    ("blueberry-open", Some Blueberry);
    ("kitakami-fly-prompt-mossui", None);
  ]

let frames = fixture "map-region"
let shifted = fixture "map-region.shifted"

let every_frame_expected _ =
  assert_that (List.length frames)
    (equal_to ~printer:string_of_int (List.length expected))

let every_frame_shifted _ =
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (9 * List.length expected))

let case (path, probes) =
  path >:: fun _ ->
  match List.assoc_opt (frame_name path) expected with
  | None -> assert_failure ("no expectation for " ^ path)
  | Some want -> assert_that (read probes) (equal_to ~printer:show_read want)

let () =
  run_test_tt_main
    ("SV map region"
    >::: [
           "every frame has an expectation" >:: every_frame_expected;
           "every frame shifted 9 ways" >:: every_frame_shifted;
         ]
         @ List.map case frames @ List.map case shifted)

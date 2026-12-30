(* Tests Eye_blink_reader blink detection and probe layout against synthetic measurements. *)

open OUnit2
open Matchers
open Bdsp_readers
module EBR = Eye_blink_reader

(* The wire types re-declared so [ppx_test_matcher] derives a matcher with one
   labelled argument per field: a field added to [Wire.probe_spec] stops this
   file compiling until the test says what it expects of it. *)
type box = Wire.box = { x : float; y : float; w : float; h : float }
[@@deriving test_matcher]

type probe_spec = Wire.probe_spec = {
  id : string;
  kind : string;
  box : box;
  delivery : Wire.delivery;
  template : string option;
  ink : Wire.color_range option;
  skip_seams : bool;
  color_range : Wire.color_range option;
  test : Wire.Line_shares.test;
  find : Wire.Blob_find.params option;
  motion_flow : Wire.Motion_flow.params option;
  keyframe : Wire.Keyframe_match.params option;
  camera_place : Wire.Camera_place.params option;
  upright_quads : Wire.Upright_quads.params option;
  ocr : Wire.Ocr.params option;
  pixel_shifts : Wire.Pixel_shifts.params option;
  scale : float option;
}
[@@deriving test_matcher]

let box_epsilon = 1e-6
let near want = float_equal ~epsilon:box_epsilon want
let full_pic : Wire.box = { x = 0.0; y = 0.0; w = 1.0; h = 1.0 }
let eye_probe_id = "bdsp_eye_player"

let test_eye_probe_spec _ =
  let hash = "abc123deadbeef" in
  let target : EBR.target =
    {
      id = eye_probe_id;
      box = { x = 0.3828; y = 0.6306; w = 0.0208; h = 0.0481 };
      template = hash;
    }
  in
  assert_that
    (EBR.probes ~picture:full_pic [ target ])
    (elements_are
       [
         match_probe_spec ~id:(equal_to eye_probe_id)
           ~kind:(equal_to "core.template_ncc@1")
           ~box:
             (match_box ~x:(near 0.3828) ~y:(near 0.6306) ~w:(near 0.0208)
                ~h:(near 0.0481))
           ~delivery:(equal_to Wire.Every) ~template:(equal_to (Some hash))
           ~ink:is_none ~skip_seams:(equal_to false) ~color_range:is_none
           ~test:is_empty ~find:is_none ~motion_flow:is_none ~keyframe:is_none
           ~camera_place:is_none ~upright_quads:is_none ~ocr:is_none
           ~pixel_shifts:is_none ~scale:is_none;
       ])

let frame : Wire.frame =
  {
    seq = 10;
    t_ms = 333.3;
    probes =
      [
        (eye_probe_id, Wire.Template_ncc { score = 0.87; x = 0.39; y = 0.64 });
        ( "other_probe",
          Wire.Color_stats
            {
              mean = { r = 10.0; g = 20.0; b = 30.0 };
              stddev = { r = 1.0; g = 1.0; b = 1.0 };
            } );
      ];
  }

let test_score_reads_template_ncc _ =
  assert_that (EBR.score frame eye_probe_id) (is_some_and (float_equal 0.87))

let test_score_ignores_other_kinds _ =
  assert_that (EBR.score frame "other_probe") is_none

let test_score_missing_probe _ = assert_that (EBR.score frame "missing") is_none
let resting = 0.90
let threshold = 0.25

let test_dip_depth _ =
  assert_that
    [
      EBR.dip_depth ~resting 0.92;
      EBR.dip_depth ~resting 0.45;
      EBR.dip_depth ~resting (-0.20);
    ]
    (elements_are
       [
         (* open eye *)
         float_equal 0.0;
         (* closed eye *)
         float_equal 0.5;
         (* a negative score clamps to 1 *)
         float_equal 1.0;
       ])

let test_is_blink_dip _ =
  assert_that
    [
      EBR.is_blink_dip ~resting ~threshold 0.85;
      EBR.is_blink_dip ~resting ~threshold 0.45;
      EBR.is_blink_dip ~resting:0.0 ~threshold 0.0;
      EBR.is_blink_dip ~resting ~threshold:0.0 0.45;
    ]
    (elements_are
       [
         equal_to ~printer:string_of_bool ~msg:"open eye" false;
         equal_to ~printer:string_of_bool ~msg:"deep drop" true;
         equal_to ~printer:string_of_bool ~msg:"non-positive resting" false;
         equal_to ~printer:string_of_bool ~msg:"non-positive threshold" false;
       ])

let () =
  run_test_tt_main
    ("eye_blink_reader"
    >::: [
           "eye probe spec" >:: test_eye_probe_spec;
           "score reads template_ncc" >:: test_score_reads_template_ncc;
           "score ignores other kinds" >:: test_score_ignores_other_kinds;
           "score of a missing probe" >:: test_score_missing_probe;
           "dip depth" >:: test_dip_depth;
           "is blink dip" >:: test_is_blink_dip;
         ])

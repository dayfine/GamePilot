(* Frame_sheet: a run's frames index read, the frames a contact sheet picks
   from it (all, spread over max, --step, --from and --to), and their labels. *)

open OUnit2
open Matchers
module F = Run_record.Frame_sheet

type frame = F.frame = {
  file : string;
  t_ms : float;
  step : string;
  why : string;
}
[@@deriving show, test_matcher]

let line n t why =
  Printf.sprintf
    {|{"file":"%06d.jpg","n":%d,"t_ms":%.1f,"step":"walk","why":"%s"}|} n n t
    why

(* Ten frames a second apart, the first taken at the event's start. *)
let index =
  String.concat "\n"
    (List.init 10 (fun i ->
         line (i + 1)
           (float_of_int (i * 1000) +. 0.5)
           (if i = 0 then "step" else "tick")))

let frames () =
  match F.of_index index with Ok frames -> frames | Error _ -> []

let window ?every_s ?from_s ?to_s max = { F.every_s; from_s; to_s; max }
let files picked = List.map (fun (f : frame) -> f.file) picked
let string_list = equal_to ~printer:[%show: string list]
let names ns = List.map (Printf.sprintf "%06d.jpg") ns

let test_reads_index _ =
  assert_that
    (F.of_index (line 1 718.3 "step" ^ "\n\n"))
    (is_ok_and_holds
       (elements_are
          [
            match_frame ~file:(equal_to "000001.jpg") ~t_ms:(float_equal 718.3)
              ~step:(equal_to "walk") ~why:(equal_to "step");
          ]))

let test_bad_line _ =
  assert_that
    (F.of_index (line 1 0. "tick" ^ "\n\n{\"n\":2}"))
    (is_error_and_holds (equal_to "index.jsonl line 3 is not a frame"))

let test_all_fit _ =
  assert_that
    (files (F.pick (window 20) (frames ())))
    (string_list (names [ 1; 2; 3; 4; 5; 6; 7; 8; 9; 10 ]))

let test_spread_over_max _ =
  assert_that
    (files (F.pick (window 4) (frames ())))
    (string_list (names [ 1; 4; 7; 10 ]))

let test_step_from_to _ =
  assert_that
    (files (F.pick (window ~every_s:2. ~from_s:3. ~to_s:8. 20) (frames ())))
    (string_list (names [ 4; 6; 8 ]))

let test_step_stops_at_max _ =
  assert_that
    (files (F.pick (window ~every_s:1. 3) (frames ())))
    (string_list (names [ 1; 2; 3 ]))

let test_labels _ =
  assert_that
    (List.map F.label (List.filteri (fun i _ -> i < 2) (frames ())))
    (string_list [ "0:00 walk step"; "0:01 walk" ])

let () =
  run_test_tt_main
    ("frame_sheet"
    >::: [
           "an index line is a frame" >:: test_reads_index;
           "a line that is not a frame is an error" >:: test_bad_line;
           "every frame when they fit" >:: test_all_fit;
           "the span spread over max frames" >:: test_spread_over_max;
           "--step, --from and --to" >:: test_step_from_to;
           "--step stops at max frames" >:: test_step_stops_at_max;
           "a label: time, event, why unless a tick" >:: test_labels;
         ])

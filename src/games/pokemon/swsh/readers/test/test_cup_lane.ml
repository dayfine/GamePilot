(* Tests SwSh's Stow-on-Side teacup lane reader on run frames
   (fixtures/cup_lane.probes.jsonl): lane-* frames show the cup in the course's
   right lane or its top bend, not-* frames show it elsewhere in the course.
   Every frame shifted in colour as another capture card might show it
   (fixtures/cup_lane.shifted.probes.jsonl, named <shift>/<frame>) reads the
   same, and the headroom test prints how far the frames sit from each limit. *)

open OUnit2
open Matchers
open Swsh_readers

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)
let frames = fixture "cup_lane"
let shifted = fixture "cup_lane.shifted"
let lane path = String.starts_with ~prefix:"lane-" (frame_name path)
let shifts = 9
let id = "swsh.cup_lane_side"
let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

let case (path, probes) =
  path >:: fun _ ->
  assert_that
    (Cup_lane.in_right_lane (measurements probes))
    (equal_to ~printer:string_of_bool ~msg:path (lane path))

let counts _ =
  let positives = List.length (List.filter (fun (p, _) -> lane p) frames) in
  assert_that positives (equal_to ~printer:string_of_int 14);
  assert_that
    (List.length frames - positives)
    (equal_to ~printer:string_of_int 17);
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (shifts * List.length frames))

let stats id pick =
  List.filter_map
    (fun (path, probes) ->
      if pick path then Switch.Box_color.read (measurements probes) id else None)
    (frames @ shifted)

let low f l = List.fold_left (fun a s -> Float.min a (f s)) Float.infinity l
let high f l = List.fold_left (fun a s -> Float.max a (f s)) 0. l
let blue (s : Switch.Box_color.stats) = s.mean.b

let red_over_green (s : Switch.Box_color.stats) =
  (s.mean.r -. s.mean.g) /. s.mean.b

(* The lane frames against each limit, and the closest not-lane frame with
   enough blue. *)
let headroom _ =
  let side = stats id lane in
  let others = stats id (fun p -> not (lane p)) in
  let blue_others = List.filter (fun s -> blue s >= 60.) others in
  Printf.printf
    "cup lane: (red - green) / blue >= %.3f (limit 0.41), blue >= %.1f (limit \
     60); not-lane frames with blue >= 60: (red - green) / blue <= %.3f\n"
    (low red_over_green side) (low blue side)
    (high red_over_green blue_others);
  assert_that (List.length side)
    (equal_to ~printer:string_of_int ((shifts + 1) * 14))

let () =
  run_test_tt_main
    ("SwSh cup lane"
    >::: [ "positives and negatives" >:: counts; "headroom" >:: headroom ]
         @ List.map case frames @ List.map case shifted)

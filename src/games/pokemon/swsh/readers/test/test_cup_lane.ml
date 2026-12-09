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
let min_blue = 63.
let min_purple_tint = 0.41

(* Red less green, over blue, as Cup_lane reads it. *)
let purple_tint (s : Switch.Box_color.stats) =
  (s.mean.r -. s.mean.g) /. s.mean.b

(* The lane frames against each limit, and the closest not-lane frames on each:
   the highest tint among those with enough blue, and the highest blue among
   those whose tint passes. *)
let headroom _ =
  let side = stats id lane in
  let others = stats id (fun p -> not (lane p)) in
  let blue_others = List.filter (fun s -> blue s >= min_blue) others in
  let tint_others =
    List.filter (fun s -> purple_tint s >= min_purple_tint) others
  in
  Printf.printf
    "cup lane: lane frames: tint >= %.3f, blue >= %.2f; not-lane frames: tint \
     <= %.3f where blue >= %.0f, blue <= %.2f where tint >= %.2f (limits: tint \
     %.2f, blue %.0f)\n"
    (low purple_tint side) (low blue side)
    (high purple_tint blue_others)
    min_blue (high blue tint_others) min_purple_tint min_purple_tint min_blue;
  assert_that (List.length side)
    (equal_to ~printer:string_of_int ((shifts + 1) * 14))

let () =
  run_test_tt_main
    ("SwSh cup lane"
    >::: [ "positives and negatives" >:: counts; "headroom" >:: headroom ]
         @ List.map case frames @ List.map case shifted)

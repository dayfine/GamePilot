(* Upstairs_column on console A and B frames of 2026-12-20, taken on a Pokemon
   Center's 2F while walking to the Direct Corner (Cerulean on A, Four Island
   on B): xNN-* stand on map x = NN (checked by talking: the Direct Corner
   attendant answers on x10-*, and one tap from x09-* and x11-* reached it),
   on row 4 below the counter or, *-row5, a row lower; *-talk shows the
   attendant's text box; none-* are outdoors at a Center's door, the
   battle-record screen and the Trade Center (blue steps against the black),
   where no column reads. The fixtures are
   probe_images output (regen_fixtures.sh upstairs_column); the shifted ones
   hold every frame at brightness x0.9 and x1.1, each channel +-12 and in
   grey 10 levels (dev/reader_fixtures/shift_frame.py). *)

open OUnit2
open Matchers
open Frlg_readers

let measurements probes : Effects.measurements = { seq = 0; t_ms = 0.; probes }
let base image = Filename.remove_extension (Filename.basename image)

(* The x a frame's name gives: xNN-..., or none. *)
let expected image =
  let name = base image in
  if String.length name > 3 && name.[0] = 'x' then
    int_of_string_opt (String.sub name 1 2)
  else None

let printer = function None -> "none" | Some x -> string_of_int x

let frame_case label (image, probes) =
  Printf.sprintf "%s: %s" label image >:: fun _ ->
  assert_that
    (Upstairs_column.player_x (measurements probes))
    (equal_to ~printer (expected image))

let read path = Image_probe_fixtures.read_image_probes path

let () =
  let switch = read "fixtures/upstairs_column.switch.probes.jsonl" in
  let shifted = read "fixtures/upstairs_column.switch.shifted.probes.jsonl" in
  run_test_tt_main
    ("Upstairs column"
    >::: List.map (frame_case "switch") switch
         @ List.map (frame_case "switch shifted") shifted
         @ [
             ( "missing probes" >:: fun _ ->
               assert_that
                 (Upstairs_column.player_x (measurements []))
                 (equal_to ~printer None) );
           ])

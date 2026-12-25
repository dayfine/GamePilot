(* Pc_move_menu on console A frames of 2026-12-24 (LeafGreen), taken by hand
   under MOVE POKéMON with six in the party: rowN-* show a Pokémon's menu with
   the arrow on row N, none-* the screens around it (the summary, with the
   trainer's name and ID blanked; the box with no menu; "Continue BOX
   operations?"; the storage menu), where no row reads.
   The fixtures are probe_images output (regen_fixtures.sh move_menu); the
   shifted ones hold every frame shifted in color
   (dev/reader_fixtures/shift_frame.py). *)

open OUnit2
open Matchers
open Frlg_readers

let measurements probes : Effects.measurements = { seq = 0; t_ms = 0.; probes }

let expected image =
  match String.split_on_char '-' (Filename.basename image) with
  | "row0" :: _ -> Some 0
  | "row1" :: _ -> Some 1
  | _ -> None

let printer = Option.fold ~none:"none" ~some:string_of_int

let frame_case label (image, probes) =
  Printf.sprintf "%s: %s" label image >:: fun _ ->
  assert_that
    (Pc_move_menu.cursor (measurements probes))
    (equal_to ~printer (expected image))

let read path = Image_probe_fixtures.read_image_probes path

let () =
  let switch = read "fixtures/move_menu.switch.probes.jsonl" in
  let shifted = read "fixtures/move_menu.switch.shifted.probes.jsonl" in
  run_test_tt_main
    ("Pc_move_menu"
    >::: List.map (frame_case "switch") switch
         @ List.map (frame_case "switch shifted") shifted
         @ [
             ( "missing probes" >:: fun _ ->
               assert_that
                 (Pc_move_menu.cursor (measurements []))
                 (equal_to ~printer None) );
           ])

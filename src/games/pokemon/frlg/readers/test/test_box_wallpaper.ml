(* Box_wallpaper: Stars vs the other 15 wallpapers on mGBA (box-titles/) and on
   Switch console B (box-titles-20261130/, walked boxes 2-14 from
   2026-11-30-01-box-census-testing-6, where walked 3 is Box 1 with Stars),
   and console B's box screens of 2026-12-15 (pc_box/: Box 1, lilac Stars
   with its rainbow band, the hand on the title or a slot; Boxes 7 to 10 of
   the 2026-12-15-s7-evo-pupitar run), each also perturbed by
   dev/reader_fixtures/shift_frame.py (brightness x0.9 and x1.1, each channel
   +-12, grey 10).

   Headroom on these frames and their shifted versions (threshold; worst ON;
   nearest OFF):
   - stars_distance (max Euclidean RGB distance across border, sky, ground):
     75.0; 56.26 (mGBA Stars bright90); 102.86 (mGBA Plain grey10). The
     2026-12-15 frames: 39.97 (Box 1 bright90); 104.86 (Box 10 City b+12). *)

open OUnit2
open Matchers
open Frlg_readers

let measurements probes : Effects.measurements = { seq = 0; t_ms = 0.; probes }

let print_bool_opt = function
  | None -> "None"
  | Some b -> Printf.sprintf "Some %b" b

let expected image =
  Some (String.starts_with ~prefix:"stars_" (Filename.basename image))

let case label (image, probes) =
  Printf.sprintf "%s: %s" label image >:: fun _ ->
  assert_that
    (Box_wallpaper.stars (measurements probes))
    (equal_to ~printer:print_bool_opt (expected image))

let fixture label path =
  List.map (case label) (Image_probe_fixtures.read_image_probes path)

let cases =
  fixture "mgba" "fixtures/wallpaper.mgba.probes.jsonl"
  @ fixture "mgba shifted" "fixtures/wallpaper.mgba.shifted.probes.jsonl"
  @ fixture "switch" "fixtures/wallpaper.switch.probes.jsonl"
  @ fixture "switch shifted" "fixtures/wallpaper.switch.shifted.probes.jsonl"

let () = run_test_tt_main ("box wallpaper" >::: cases)

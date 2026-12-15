(* Daycare_man on console B's frames of 2026-12-13, leaving the Four Island Day
   Care house by its mat onto (12, 14): egg-* with the man on (16, 14) (an egg
   waited: he offered it), no-egg-* with him on (16, 13) (he said the two are
   "doing fine"), fade-* from the door's reveal, exiting-* with the player
   still on the door tile, and black-* / inside-* from before the warp. The
   fixtures are probe_images output (regen_fixtures.sh daycare_man); the
   shifted fixtures hold every frame at brightness x0.9 and x1.1, each channel
   +-12 and in grey 10 levels (dev/reader_fixtures/shift_frame.py). An egg is
   read exactly on the egg-* frames, and the scene holds on every egg-* and
   no-egg-* frame. The test prints the man box's distance from grass and the
   anchors' worst distance and flatness. *)

open OUnit2
open Matchers
open Frlg_readers

let measurements probes : Effects.measurements = { seq = 0; t_ms = 0.; probes }
let base image = Filename.remove_extension (Filename.basename image)
let has prefix image = String.starts_with ~prefix (base image)
let egg image = has "egg-" image
let at_pose image = egg image || has "no-egg-" image

let frame_case label (image, probes) =
  let m = measurements probes in
  Printf.sprintf "%s: %s" label image >:: fun _ ->
  assert_that
    (Daycare_man.egg_waiting m)
    (equal_to ~printer:string_of_bool (egg image));
  if at_pose image then
    assert_that (Daycare_man.scene m) (equal_to ~printer:string_of_bool true)

let shares (s : Solid_color.stats) =
  let sum = Solid_color.sum s.mean in
  (s.mean.r /. sum, s.mean.g /. sum, s.mean.b /. sum)

let distance (s : Solid_color.stats) (ratio : Wire.rgb) =
  let r, g, b = shares s in
  Float.sqrt
    (((r -. ratio.r) ** 2.) +. ((g -. ratio.g) ** 2.) +. ((b -. ratio.b) ** 2.))

let stddev_sum (s : Solid_color.stats) = Solid_color.sum s.stddev
let grass : Wire.rgb = { r = 0.200; g = 0.447; b = 0.353 }

(* The man box on egg frames: how far from plain grass it is (distance, or
   flatness when near). On no-egg frames: how close to grass. *)
let headroom images =
  let man on =
    List.filter_map
      (fun (image, probes) ->
        if (not (at_pose image)) || egg image <> on then None
        else Solid_color.read (measurements probes) Daycare_man.man_id)
      images
  in
  let worst f pick init l = List.fold_left (fun a s -> pick a (f s)) init l in
  Printf.printf
    "headroom daycare man: egg frames' man box distance from grass at least \
     %.3f or stddev sum at least %.0f; no-egg frames' at most %.3f and %.0f \
     (limits %.2f, %.0f)\n"
    (worst (fun s -> distance s grass) min 9. (man true))
    (worst stddev_sum min 999. (man true))
    (worst (fun s -> distance s grass) max 0. (man false))
    (worst stddev_sum max 0. (man false))
    Daycare_man.max_distance Daycare_man.max_stddev_sum

let read path = Image_probe_fixtures.read_image_probes path

let () =
  let switch = read "fixtures/daycare_man.switch.probes.jsonl" in
  let shifted = read "fixtures/daycare_man.switch.shifted.probes.jsonl" in
  headroom switch;
  run_test_tt_main
    ("Daycare man"
    >::: List.map (frame_case "switch") switch
         @ List.map (frame_case "switch shifted") shifted
         @ [
             ( "missing probes" >:: fun _ ->
               assert_that
                 (Daycare_man.egg_waiting (measurements []))
                 (equal_to ~printer:string_of_bool false) );
           ])

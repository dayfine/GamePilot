(* Radar_north on console A's frames (images/radar): Violet outside the
   player's house, the camera turned between frames so the N sits at four
   N angles (one frame with a second green blob in the radar, one with a green
   roof), and a frame with no minimap. Each reads its angle to within a
   degree, or none; and each frame with its colors shifted as another capture
   card might show it (fixtures/radar.shifted.probes.jsonl, regen_fixture.sh)
   never reads a wrong angle: within a degree of the frame's, or none. A
   miss is allowed, as for PLZA's minimap arrow: the fork's green range (blue
   80 at most, green 230 at most) drops the N with blue plus 12 and at
   brightness times 1.1, the N's fill then under the template's bounds. Also the angle's quadrants on blobs made up
   around the radar's centre. *)

open OUnit2
open Matchers
open Sv_readers

let degrees = Float.pi /. 180.
let one_degree = degrees
let fixture path = Image_probe_fixtures.read_image_probes path

let read probes =
  let m : Effects.measurements = { seq = 1; t_ms = 0.; probes } in
  Radar_north.read m

let frame_name path = Filename.remove_extension (Filename.basename path)

(* The read angle's gap to [deg], either way round: near 0 within a
   degree, so 359.9 reads as 0. *)
let gap_to deg b =
  let full = 2. *. Float.pi in
  Float.rem (b -. (deg *. degrees) +. (1.5 *. full)) full -. (full /. 2.)

let angle_is deg read =
  assert_that
    (Option.map (gap_to deg) read)
    (is_some_and (float_equal ~epsilon:one_degree 0.))

(* The frame, then the N's angle in degrees, if any. *)
let expected =
  [
    ("bearing-270-two-green", Some 270.);
    ("bearing-316", Some 316.);
    ("bearing-357", Some 357.);
    ("bearing-62-green-house", Some 62.);
    ("no-radar", None);
  ]

let frames = fixture "fixtures/radar.probes.jsonl"

let frame_case (name, deg) =
  name >:: fun _ ->
  match List.find_opt (fun (p, _) -> frame_name p = name) frames with
  | None -> assert_failure ("no frame " ^ name)
  | Some (_, probes) -> (
      match deg with
      | Some d -> angle_is d (read probes)
      | None -> assert_that (read probes) is_none)

let every_frame_expected _ =
  assert_that (List.length frames) (equal_to ~printer:string_of_int 5)

let shifted_cases =
  List.map
    (fun (path, probes) ->
      path >:: fun _ ->
      let name = frame_name path in
      match List.find_opt (fun (p, _) -> frame_name p = name) frames with
      | None -> assert_failure ("no original for " ^ path)
      | Some (_, original) -> (
          match read original with
          | Some b -> (
              match read probes with
              | None -> ()
              | got ->
                  assert_that got
                    (is_some_and (float_equal ~epsilon:one_degree b)))
          | None -> assert_that (read probes) is_none))
    (fixture "fixtures/radar.shifted.probes.jsonl")

(* A blob shaped as the template, its centre 145 px from the radar's centre
   (1739.7, 899.4) at [deg] clockwise from up. *)
let blob_at deg : Wire.Blob_find.blob =
  let r = 145. and a = deg *. degrees and side = 16. in
  let cx = 1739.7 +. (r *. Float.sin a) and cy = 899.4 -. (r *. Float.cos a) in
  {
    filter = 0;
    x = cx -. (side /. 2.);
    y = cy -. (side /. 2.);
    w = side;
    h = side;
    fill = 0.7;
    stray = None;
    score = Some 20.;
    overlap = None;
    ground = None;
  }

let quadrant deg =
  Printf.sprintf "a blob at %.0f degrees" deg >:: fun _ ->
  angle_is deg (Radar_north.north_angle_of_blobs [ blob_at deg ])

let off_ring _ =
  let b = blob_at 90. in
  assert_that
    (Radar_north.north_angle_of_blobs [ { b with x = b.x -. 40. } ])
    is_none

let split_n_blob _ =
  (* Live Switch capture splits the 16x16 N glyph along its thin diagonal
     into two side-by-side fragments (e.g. w=8 + w=9 at heading ~244 deg). *)
  let b = blob_at 115. in
  let left = { b with w = 8.; score = Some 60.3 } in
  let right = { b with x = b.x +. 7.; w = 9.; score = Some 63.2 } in
  angle_is 115. (Radar_north.north_angle_of_blobs [ left; right ])

let () =
  run_test_tt_main
    ("Radar_north"
    >::: [ "every frame has an expectation" >:: every_frame_expected ]
         @ List.map frame_case expected
         @ List.map quadrant [ 0.; 45.; 135.; 225.; 315. ]
         @ [
             "a blob off the ring" >:: off_ring;
             "split N glyph fragments merge on the ring" >:: split_n_blob;
           ]
         @ shifted_cases)

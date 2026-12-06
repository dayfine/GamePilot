(* Sv_readers.Minimap_position: binary PGM (P5) parsing, de-rotated minimap
   localization against assets/maps/poco_path.pgm, bounded local search, and
   flat-frame rejection.

   Fixtures (fixtures/minimap/*.pgm): 230x230 8-bit grayscale crops centred on
   (1740, 899) from live 1080p Scarlet captures on console A (2026-12-01, Poco
   Path): poco_start (at 01.07 start, N=21.2 deg), poco_south (after walking
   south along the path), poco_rot_a (N=21.2 deg) and poco_rot_b (same standing
   spot after a 53 deg camera turn, N=327.8 deg). [measurements_of_patch] wraps
   those raw pixel bytes in a [Wire.Gray_pixels] probe result, standing in for
   the daemon's [core.gray_pixels@1] frame payload over [Minimap_position.box].
   The north angle is supplied directly rather than through a live
   [Radar_north] probe, so the test isolates [Minimap_position]'s de-rotation
   and NCC matching. *)

open OUnit2
open Matchers
open Sv_readers

let deg_to_rad d = d *. Float.pi /. 180.
let read_file path = In_channel.with_open_bin path In_channel.input_all

let load_pgm_pixels path =
  let bytes = read_file path in
  let header_end =
    let rec find_nl count i =
      if count = 3 then i
      else if bytes.[i] = '\n' then find_nl (count + 1) (i + 1)
      else find_nl count (i + 1)
    in
    find_nl 0 0
  in
  String.sub bytes header_end (String.length bytes - header_end)

let measurements_of_patch pixels : Effects.measurements =
  {
    seq = 1;
    t_ms = 0.;
    probes =
      [
        ( Minimap_position.id,
          Wire.Gray_pixels { width = 230; height = 230; pixels } );
      ];
  }

let load_poco_ref () =
  match
    Minimap_position.of_pgm (read_file "../../assets/maps/poco_path.pgm")
  with
  | Ok r -> r
  | Error e -> assert_failure ("failed to load poco_path.pgm: " ^ e)

let test_pgm_errors _ =
  assert_that (Minimap_position.of_pgm "P2\n1 1\n255\n0") is_error;
  assert_that (Minimap_position.of_pgm "P5\n2 2\n255\nabc") is_error;
  assert_that (Minimap_position.of_pgm "P5\n2 2\n128\nabcd") is_error;
  match Minimap_position.of_pgm "P5\n# comment\n2 2\n255\nabcd" with
  | Ok r -> assert_that (Minimap_position.reference_size r) (equal_to (2, 2))
  | Error e -> assert_failure ("unexpected error: " ^ e)

let test_rotation_invariance _ =
  let ref_map = load_poco_ref () in
  let pa = load_pgm_pixels "fixtures/minimap/poco_rot_a.pgm" in
  let pb = load_pgm_pixels "fixtures/minimap/poco_rot_b.pgm" in
  match
    ( Minimap_position.read_match ref_map ~north_rad:(deg_to_rad 21.2)
        (measurements_of_patch pa),
      Minimap_position.read_match ref_map ~north_rad:(deg_to_rad 327.8)
        (measurements_of_patch pb) )
  with
  | Some ma, Some mb ->
      assert_bool
        (Printf.sprintf "low score a=%.3f b=%.3f" ma.score mb.score)
        (ma.score >= 0.80 && mb.score >= 0.80);
      let d =
        Float.hypot (ma.point.x -. mb.point.x) (ma.point.y -. mb.point.y)
      in
      assert_bool
        (Printf.sprintf "rotation drift %.2f px: (%.1f,%.1f) vs (%.1f,%.1f)" d
           ma.point.x ma.point.y mb.point.x mb.point.y)
        (d <= 2.5)
  | _ -> assert_failure "expected both rotated minimaps to match"

let test_walk_displacement _ =
  let ref_map = load_poco_ref () in
  let p0 = load_pgm_pixels "fixtures/minimap/poco_start.pgm" in
  let p2 = load_pgm_pixels "fixtures/minimap/poco_south.pgm" in
  match
    ( Minimap_position.read ref_map ~north_rad:(deg_to_rad 21.2)
        (measurements_of_patch p0),
      Minimap_position.read ref_map ~north_rad:(deg_to_rad 21.2)
        (measurements_of_patch p2) )
  with
  | Some a, Some b ->
      let dx = b.x -. a.x and dy = b.y -. a.y in
      let dist = Float.hypot dx dy in
      assert_bool
        (Printf.sprintf
           "expected south-southeast walk ~14 px, got (%.1f, %.1f) dist=%.1f" dx
           dy dist)
        (dy > 10. && dist >= 11. && dist <= 18.);
      (* Also check restricted search around a finds the same spot *)
      let c =
        Minimap_position.read ~around:(a, 30.) ref_map
          ~north_rad:(deg_to_rad 21.2) (measurements_of_patch p2)
      in
      assert_that c (is_some_and (equal_to b))
  | _ -> assert_failure "expected start and south frames to match"

let crop_pgm_top path rows =
  let bytes = read_file path in
  match Minimap_position.of_pgm bytes with
  | Error e -> assert_failure ("failed to load pgm: " ^ e)
  | Ok r -> (
      let w, h = Minimap_position.reference_size r in
      let pixels = load_pgm_pixels path in
      let new_h = h - rows in
      let cropped =
        Printf.sprintf "P5\n%d %d\n255\n%s" w new_h
          (String.sub pixels (rows * w) (new_h * w))
      in
      match Minimap_position.of_pgm cropped with
      | Ok cr -> cr
      | Error e -> assert_failure ("failed to crop pgm: " ^ e))

let test_near_edge_localization _ =
  let full_ref = load_poco_ref () in
  let p0 = load_pgm_pixels "fixtures/minimap/poco_start.pgm" in
  let north_rad = deg_to_rad 21.2 in
  let meas = measurements_of_patch p0 in
  match Minimap_position.read full_ref ~north_rad meas with
  | None -> assert_failure "expected poco_start to localize on full ref"
  | Some a -> (
      (* Crop the top so the pin sits at y = 85 (< outer_radius = 105). *)
      let crop_top = int_of_float (Float.round a.y) - 85 in
      let cropped_ref =
        crop_pgm_top "../../assets/maps/poco_path.pgm" crop_top
      in
      match Minimap_position.read_match cropped_ref ~north_rad meas with
      | None -> assert_failure "expected near-edge pin to localize"
      | Some m ->
          assert_bool
            (Printf.sprintf "low near-edge score %.3f" m.score)
            (m.score >= 0.80);
          let expected_y = a.y -. float_of_int crop_top in
          let d = Float.hypot (m.point.x -. a.x) (m.point.y -. expected_y) in
          assert_bool
            (Printf.sprintf
               "near-edge drift %.2f px: got (%.1f, %.1f), expected (%.1f, \
                %.1f)"
               d m.point.x m.point.y a.x expected_y)
            (d <= 2.5))

(* 02.21's first frame (console A, Scarlet, 2026-12-06, day): standing on
   Area One Central's Pokémon Center, four wild Pokémon icons in the ring;
   area_one_center_ref is west_province_one.pgm's (400, 700) to (800, 1100). The
   whole ring matched (141, 196) here, (541, 896) on the map, at 0.34. *)
let test_icons_left_out_of_a_weak_match _ =
  let ref_map =
    match
      Minimap_position.of_pgm
        (read_file "fixtures/minimap/area_one_center_ref.pgm")
    with
    | Ok r -> r
    | Error e -> assert_failure e
  in
  let m =
    measurements_of_patch
      (load_pgm_pixels "fixtures/minimap/area_one_center.pgm")
  in
  match
    Minimap_position.read_match
      ~around:({ x = 206.; y = 208. }, 80.)
      ref_map ~north_rad:(deg_to_rad 348.18) m
  with
  | Some { point; score } ->
      let off = Float.hypot (point.x -. 201.) (point.y -. 200.) in
      assert_bool
        (Printf.sprintf "expected (201, 200) at > 0.8, got (%.0f, %.0f) at %.2f"
           point.x point.y score)
        (off < 6. && score > 0.8)
  | None -> assert_failure "expected a match"

let area_one_ref () =
  match
    Minimap_position.of_pgm
      (read_file "fixtures/minimap/area_one_center_ref.pgm")
  with
  | Ok r -> r
  | Error e -> assert_failure e

let heading_deg fixture ~around =
  let m = measurements_of_patch (load_pgm_pixels fixture) in
  Option.map
    (fun r -> r *. 180. /. Float.pi)
    (Minimap_heading.read (area_one_ref ()) ~around m)

let within ~deg ~of_ got =
  let d = Float.abs (Float.rem (got -. of_ +. 540.) 360. -. 180.) in
  assert_bool (Printf.sprintf "expected %.0f deg, got %.1f" of_ got) (d <= deg)

(* The radar read the N at 348.18 degrees on this frame. *)
let test_heading_by_map_matches_the_radar _ =
  match
    heading_deg "fixtures/minimap/area_one_center.pgm"
      ~around:{ x = 201.; y = 200. }
  with
  | Some got -> within ~deg:5. ~of_:348.18 got
  | None -> assert_failure "expected a heading"

(* 02.21 (2026-12-06): wild Pokémon icons hid the N, which showed at about 30
   degrees; (170, 275) is (570, 975) on west_province_one. *)
let test_heading_by_map_with_the_n_hidden _ =
  match
    heading_deg "fixtures/minimap/area_one_south_hidden_n.pgm"
      ~around:{ x = 170.; y = 275. }
  with
  | Some got -> within ~deg:8. ~of_:30. got
  | None -> assert_failure "expected a heading"

let test_flat_frame_rejected _ =
  let ref_map = load_poco_ref () in
  let flat = String.make (230 * 230) '\000' in
  assert_that
    (Minimap_position.read ref_map ~north_rad:0. (measurements_of_patch flat))
    is_none

let suite =
  "Sv_readers.Minimap_position"
  >::: [
         "pgm parsing and errors" >:: test_pgm_errors;
         "the heading by map matches the radar's N"
         >:: test_heading_by_map_matches_the_radar;
         "the heading by map with the N hidden"
         >:: test_heading_by_map_with_the_n_hidden;
         "icons are left out of a weak match"
         >:: test_icons_left_out_of_a_weak_match;
         "rotation invariance across 53 deg camera turn"
         >:: test_rotation_invariance;
         "walk displacement and bounded search" >:: test_walk_displacement;
         "near-edge localization within outer_radius of top border"
         >:: test_near_edge_localization;
         "flat black frame returns None" >:: test_flat_frame_rejected;
       ]

let () = run_test_tt_main suite

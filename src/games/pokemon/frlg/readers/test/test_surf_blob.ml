(* Surf_blob on frames of the player surfing on Route 20 and standing on land
   (Fuchsia City and its Center, Route 19's sand and shore): console B's frames
   of 2026-11-30-26-seafoam-west-entrance-testing-5 and mGBA's of the same
   checkpoint, and mGBA's of Seafoam Islands B3F and B2F (surfing where
   29-seafoam-b2f-boulders drops, standing on B3F's shore and B2F's floor),
   named surfing-* or land-*. The fixtures are probe_images output
   (regen_fixtures.sh surf); the shifted fixtures hold every frame at
   brightness x0.9 and x1.1, each channel +-12 and in grey 10 levels
   (dev/reader_fixtures/shift_frame.py), and each must read the same. The test
   prints the headroom of the reader's thresholds. *)

open OUnit2
open Matchers
open Frlg_readers

let measurements probes : Effects.measurements = { seq = 0; t_ms = 0.; probes }
let base image = Filename.remove_extension (Filename.basename image)
let surfing_image image = String.starts_with ~prefix:"surfing-" (base image)

(* One case a frame: the reader says surfing exactly on the surfing-* frames. *)
let frame_case label (image, probes) =
  Printf.sprintf "%s: %s" label image >:: fun _ ->
  assert_that
    (Surf_blob.surfing (measurements probes))
    (equal_to ~printer:string_of_bool (surfing_image image))

let stats probes = Solid_color.read (measurements probes) Surf_blob.probe_id

(* The worst channel sum, blue over red and blue over green, surfing and on
   land. *)
let headroom images =
  let read =
    List.filter_map
      (fun (image, probes) ->
        Option.map
          (fun (s : Solid_color.stats) ->
            ( surfing_image image,
              Solid_color.sum s.mean,
              s.mean.b -. s.mean.r,
              s.mean.b -. s.mean.g ))
          (stats probes))
      images
  in
  let worst on f pick init =
    List.fold_left
      (fun a (o, sum, br, bg) -> if o = on then pick a (f sum br bg) else a)
      init read
  in
  Printf.printf
    "headroom surf blob: surfing sum at most %.0f (limit %.0f), blue over red \
     at least %.0f (limit %.0f), blue over green at least %.0f (limit %.0f); \
     on land sum at least %.0f, blue over red at most %.0f\n"
    (worst true (fun s _ _ -> s) max 0.)
    Surf_blob.max_sum
    (worst true (fun _ br _ -> br) min 255.)
    Surf_blob.min_blue_over_red
    (worst true (fun _ _ bg -> bg) min 255.)
    Surf_blob.min_blue_over_green
    (worst false (fun s _ _ -> s) min 765.)
    (worst false (fun _ br _ -> br) max (-255.))

(* The legs band's worst channel sum, surfing and on land. *)
let legs_headroom images =
  let sums on =
    List.filter_map
      (fun (image, probes) ->
        if surfing_image image <> on then None
        else
          Option.map
            (fun (s : Solid_color.stats) -> Solid_color.sum s.mean)
            (Solid_color.read (measurements probes) Surf_blob.legs_probe_id))
      images
  in
  Printf.printf
    "headroom surf legs: surfing sum at most %.0f (limit %.0f); on land at \
     least %.0f\n"
    (List.fold_left max 0. (sums true))
    Surf_blob.max_legs_sum
    (List.fold_left min 765. (sums false))

let fixture name =
  Image_probe_fixtures.read_image_probes
    (Printf.sprintf "fixtures/surf.%s.probes.jsonl" name)

let sets =
  [ "switch"; "switch.shifted"; "mgba"; "mgba.shifted" ]
  |> List.map (fun name -> (name, fixture name))

(* Every set holds both kinds of frame, so no set passes on one answer. *)
let set_has_both (name, images) =
  name ^ " has surfing and land frames" >:: fun _ ->
  assert_that
    (List.sort_uniq compare (List.map (fun (i, _) -> surfing_image i) images))
    (elements_are [ equal_to false; equal_to true ])

let color_stats (r, g, b) =
  Wire.Color_stats { mean = { r; g; b }; stddev = { r = 0.; g = 0.; b = 0. } }

let reading_case label ~blob ~legs expected =
  label >:: fun _ ->
  let m =
    measurements
      [
        (Surf_blob.probe_id, color_stats blob);
        (Surf_blob.legs_probe_id, color_stats legs);
      ]
  in
  assert_that (Surf_blob.surfing m) (equal_to ~printer:string_of_bool expected)

(* Readings from 2026-12-17-z1-auto-tangela-testing-1 (Route 21 surfing and
   stepping directly onto dark tall grass) and Route 24 tall grass on mGBA. *)
let route21_cases =
  [
    reading_case "route 21 tall grass standing (wire.jsonl)"
      ~blob:(73.36, 167.97, 89.46) ~legs:(59.55, 148.65, 60.34) false;
    reading_case "route 21 tall grass mid-step" ~blob:(73.61, 150.01, 85.81)
      ~legs:(53.41, 108.17, 43.29) false;
    reading_case "route 21 tall grass shifted greener-down blue-up"
      ~blob:(73.61, 138.01, 97.81) ~legs:(53.41, 96.17, 55.29) false;
    reading_case "route 24 tall grass on mGBA" ~blob:(78.10, 155.74, 89.94)
      ~legs:(61.26, 134.96, 64.68) false;
    reading_case "route 21 surfing south (dark wave)"
      ~blob:(72.24, 78.95, 129.97) ~legs:(50.24, 54.17, 108.22) true;
    reading_case "route 21 surfing south (light wave)"
      ~blob:(88.25, 87.30, 132.58) ~legs:(54.07, 55.80, 98.49) true;
    reading_case "route 21 surfing east before shore"
      ~blob:(81.76, 85.65, 129.18) ~legs:(71.65, 65.43, 105.09) true;
  ]

let () =
  headroom (List.concat_map snd sets);
  legs_headroom (List.concat_map snd sets);
  run_test_tt_main
    ("surf blob"
    >::: List.map set_has_both sets @ route21_cases
         @ List.concat_map
             (fun (name, images) -> List.map (frame_case name) images)
             sets)

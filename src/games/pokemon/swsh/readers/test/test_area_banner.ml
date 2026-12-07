(* Tests SwSh's area-name banner reader on run frames
   (fixtures/area_banner.probes.jsonl): <area>-<n> frames show the settled
   banner of that area, not-* frames show no banner, or one sliding in or
   fading out. Every frame shifted in colour as another capture card might
   show it (fixtures/area_banner.shifted.probes.jsonl, named <shift>/<frame>)
   reads the same, and the headroom test prints how far the frames sit from
   each limit. *)

open OUnit2
open Matchers
open Swsh_readers

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)
let frames = fixture "area_banner"
let shifted = fixture "area_banner.shifted"
let shifts = 9
let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

let slug name =
  String.map (fun c -> if c = ' ' then '-' else c) (String.lowercase_ascii name)

(* The area a frame's name gives: its name less the trailing "-<n>". *)
let expected path =
  let name = frame_name path in
  match String.rindex_opt name '-' with
  | Some i when not (String.starts_with ~prefix:"not-" name) ->
      let stem = String.sub name 0 i in
      List.find_map
        (fun (area, _) -> if slug area = stem then Some area else None)
        Area_banner.measured
  | _ -> None

let printer = function Some s -> s | None -> "none"

let case (path, probes) =
  path >:: fun _ ->
  let m = measurements probes in
  let why =
    Printf.sprintf "%s (shown %b, %s)" path (Area_banner.shown m)
      (match Area_banner.read m with
      | Some s -> Area_banner.signature_to_string s
      | None -> "no signature")
  in
  assert_that (Area_banner.area m) (equal_to ~printer ~msg:why (expected path));
  match expected path with
  | Some _ -> ()
  | None ->
      assert_that
        (Option.is_some (Area_banner.read m))
        (equal_to ~printer:string_of_bool ~msg:path false)

let counts _ =
  let positives =
    List.filter (fun (p, _) -> Option.is_some (expected p)) frames
  in
  assert_that (List.length positives) (equal_to ~printer:string_of_int 12);
  assert_that
    (List.length frames - List.length positives)
    (equal_to ~printer:string_of_int 11);
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (shifts * List.length frames))

let shows _ =
  assert_that (Area_banner.shows "Hammerlocke Hills") is_error;
  let bridge_field = Area_banner.shows "Bridge Field" in
  assert_that
    (Result.is_ok bridge_field)
    (equal_to ~printer:string_of_bool true);
  bridge_field
  |> Result.iter (fun shows ->
         List.iter
           (fun (path, probes) ->
             assert_that
               (shows (measurements probes))
               (equal_to ~printer:string_of_bool ~msg:path
                  (expected path = Some "Bridge Field")))
           (frames @ shifted))

let gaps (seen : Area_banner.signature) (ref : Area_banner.signature) =
  ( Float.abs (seen.width -. ref.width),
    List.fold_left2
      (fun a x y -> Float.max a (Float.abs (x -. y)))
      0. seen.profile ref.profile )

let signatures =
  List.filter_map
    (fun (path, probes) ->
      match (expected path, Area_banner.read (measurements probes)) with
      | Some area, Some s -> Some (area, s)
      | _ -> None)
    (frames @ shifted)

(* Each area's frames against their own signature (the largest gaps), and
   against every other area's (the smallest: both gaps must stay over a limit
   for a wrong area to be refused, so the larger of the two counts). *)
let headroom _ =
  List.iter
    (fun (area, ref) ->
      let own = List.filter (fun (a, _) -> a = area) signatures in
      let w, p =
        List.fold_left
          (fun (w, p) (_, s) ->
            let dw, dp = gaps s ref in
            (Float.max w dw, Float.max p dp))
          (0., 0.) own
      in
      let others =
        List.fold_left
          (fun acc (a, s) ->
            if a = area then acc
            else
              let dw, dp = gaps s ref in
              Float.min acc
                (Float.max
                   (dw /. Area_banner.max_width_gap)
                   (dp /. Area_banner.max_profile_gap)))
          Float.infinity signatures
      in
      Printf.printf
        "area banner %s: %d frames, width gap <= %.3f (limit %.3f), profile \
         gap <= %.2f (limit %.2f); nearest other area at %.1fx a limit\n"
        area (List.length own) w Area_banner.max_width_gap p
        Area_banner.max_profile_gap others;
      assert_that (List.length own > 0) (equal_to ~printer:string_of_bool true))
    Area_banner.measured

let stats id pick =
  List.filter_map
    (fun (path, probes) ->
      if pick path then Switch.Box_color.read (measurements probes) id else None)
    (frames @ shifted)

let crimson_distance (s : Switch.Box_color.stats) =
  let total = Switch.Solid_color.sum s.mean in
  Switch.Solid_color.distance
    { r = s.mean.r /. total; g = s.mean.g /. total; b = s.mean.b /. total }
    { r = 0.64; g = 0.10; b = 0.26 }

let high f l = List.fold_left (fun a s -> Float.max a (f s)) 0. l
let shown_frame path = Option.is_some (expected path)

(* The banner frames' bar and band against the limits of [shown]. *)
let bar_headroom _ =
  let bar = stats "swsh.area_banner_bar" shown_frame in
  let band = stats "swsh.area_banner_band" shown_frame in
  let spread (s : Switch.Box_color.stats) = Switch.Solid_color.sum s.stddev in
  Printf.printf
    "area banner bar: crimson distance <= %.3f (limit 0.08), stddev sum <= \
     %.1f (limit 40); band: sum <= %.1f (limit 300), stddev sum <= %.1f (limit \
     40)\n"
    (high crimson_distance bar)
    (high spread bar)
    (high
       (fun (s : Switch.Box_color.stats) -> Switch.Solid_color.sum s.mean)
       band)
    (high spread band);
  assert_that (List.length bar)
    (equal_to ~printer:string_of_int ((shifts + 1) * 12))

let () =
  run_test_tt_main
    ("SwSh area banner"
    >::: [
           "positives and negatives" >:: counts;
           "shows" >:: shows;
           "headroom" >:: headroom;
           "bar headroom" >:: bar_headroom;
         ]
         @ List.map case frames @ List.map case shifted)

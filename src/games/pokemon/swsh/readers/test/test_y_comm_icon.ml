(* Tests SwSh's Y-Comm icon reader on run frames (fixtures/y_comm.probes.jsonl):
   free-* frames show the icon in free control, not-* frames are a menu, a map,
   a dialog, a battle, a fade or a Gym mission. Every frame shifted in colour
   as another capture card might show it (fixtures/y_comm.shifted.probes.jsonl,
   named <shift>/<frame>) reads the same, and the headroom test prints how far
   the frames sit from each limit. *)

open OUnit2
open Matchers
open Swsh_readers

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)
let frames = fixture "y_comm"
let shifted = fixture "y_comm.shifted"
let free path = String.starts_with ~prefix:"free-" (frame_name path)
let shifts = 9
let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

let case (path, probes) =
  path >:: fun _ ->
  assert_that
    (Y_comm_icon.shown (measurements probes))
    (equal_to ~printer:string_of_bool ~msg:path (free path))

let counts _ =
  let positives = List.length (List.filter (fun (p, _) -> free p) frames) in
  assert_that positives (equal_to ~printer:string_of_int 8);
  assert_that
    (List.length frames - positives)
    (equal_to ~printer:string_of_int 7);
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (shifts * List.length frames))

let stats id pick =
  List.filter_map
    (fun (path, probes) ->
      if pick path then Switch.Box_color.read (measurements probes) id else None)
    (frames @ shifted)

let low f l = List.fold_left (fun a s -> Float.min a (f s)) Float.infinity l
let high f l = List.fold_left (fun a s -> Float.max a (f s)) 0. l
let lowest (c : Wire.rgb) = Float.min c.r (Float.min c.g c.b)

let white_corners probes =
  List.for_all
    (fun id ->
      match Switch.Box_color.read (measurements probes) id with
      | Some s -> lowest s.mean >= 205.
      | None -> false)
    [ "swsh.y_comm_left"; "swsh.y_comm_right" ]

(* The free frames' corners and stem against each limit, and the reddest stem
   of a not-free frame whose corners pass, which only the stem's red rejects. *)
let headroom _ =
  let corners =
    stats "swsh.y_comm_left" free @ stats "swsh.y_comm_right" free
  in
  let stem = stats "swsh.y_comm_stem" free in
  let white_other =
    List.filter
      (fun (path, probes) -> (not (free path)) && white_corners probes)
      (frames @ shifted)
  in
  let other_stem =
    stats "swsh.y_comm_stem" (fun p -> List.mem_assoc p white_other)
  in
  Printf.printf
    "y-comm corners: darkest channel >= %.1f (limit 205), stddev sum <= %.1f \
     (limit 45)\n"
    (low (fun (s : Switch.Box_color.stats) -> lowest s.mean) corners)
    (high
       (fun (s : Switch.Box_color.stats) -> Switch.Solid_color.sum s.stddev)
       corners);
  Printf.printf
    "y-comm stem: blue >= %.1f (limit 140), red <= %.1f (limit 130), green <= \
     %.1f (limit 175); %d not-free frames with white corners, stem red >= %.1f\n"
    (low (fun (s : Switch.Box_color.stats) -> s.mean.b) stem)
    (high (fun (s : Switch.Box_color.stats) -> s.mean.r) stem)
    (high (fun (s : Switch.Box_color.stats) -> s.mean.g) stem)
    (List.length other_stem)
    (low (fun (s : Switch.Box_color.stats) -> s.mean.r) other_stem);
  assert_that (List.length stem)
    (equal_to ~printer:string_of_int ((shifts + 1) * 8))

let () =
  run_test_tt_main
    ("SwSh Y-Comm icon"
    >::: [ "positives and negatives" >:: counts; "headroom" >:: headroom ]
         @ List.map case frames @ List.map case shifted)

(* Tests SwSh's Y-Comm icon reader on run frames (scenes/y_comm, probed into
   fixtures/scenes.probes.jsonl): free-* frames show the icon in free control,
   not-* frames are a menu, a map, a dialog, a battle, a fade or a Gym mission.
   Every frame shifted in colour as another capture card might show it
   (fixtures/y_comm.shifted.probes.jsonl, named <shift>/<frame>) reads the
   same, and the headroom test prints how far the frames sit from each limit. *)

open OUnit2
open Matchers
open Swsh_readers
module Scenes = Reader_test_scenes

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let load_scenes () =
  match Scenes.load_scenes "fixtures/scenes.probes.jsonl" with
  | Ok frames -> frames
  | Error msg -> assert_failure msg

let scenes = load_scenes ()
let theme_frames = (Scenes.theme_frames ~theme:"y_comm" scenes).in_theme
let shifted = fixture "y_comm.shifted"
let frame_name path = Filename.remove_extension (Filename.basename path)
let shifts = 9
let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

let expected : (string * bool) list =
  [
    ("free-galar-mine", true);
    ("free-hulbury-lighthouse", true);
    ("free-inn-speech-bubble", true);
    ("free-motostoke-after-scene", true);
    ("free-route-5-bridge", true);
    ("free-turffield-gym-lobby", true);
    ("free-white-glow", true);
    ("free-wild-area-grass", true);
    ("not-battle-menu", false);
    ("not-hulbury-gym-mission", false);
    ("not-mission-cleared-dialog", false);
    ("not-town-map", false);
    ("not-turffield-gym-mission", false);
    ("not-white-fade", false);
    ("not-x-menu", false);
  ]

let free path = List.assoc (frame_name path) expected

let y_comm_theme _ =
  let check (frame : Scenes.scene_frame) want =
    let got = Y_comm_icon.shown (measurements frame.probes) in
    if got = want then Ok ()
    else Error (Printf.sprintf "expected %b, got %b" want got)
  in
  match Scenes.check_theme ~theme:"y_comm" ~frames:scenes ~expected ~check with
  | Ok () -> ()
  | Error errs ->
      assert_failure
        (String.concat "\n" (List.map Scenes.format_theme_error errs))

let shifted_case (path, probes) =
  path >:: fun _ ->
  assert_that
    (Y_comm_icon.shown (measurements probes))
    (equal_to ~printer:string_of_bool ~msg:path (free path))

let counts _ =
  let positives = List.length (List.filter snd expected) in
  assert_that positives (equal_to ~printer:string_of_int 8);
  assert_that
    (List.length expected - positives)
    (equal_to ~printer:string_of_int 7);
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (shifts * List.length expected))

let all_frames =
  List.map (fun (f : Scenes.scene_frame) -> (f.path, f.probes)) theme_frames
  @ shifted

let stats id pick =
  List.filter_map
    (fun (path, probes) ->
      if pick path then Switch.Box_color.read (measurements probes) id else None)
    all_frames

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
      all_frames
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
    >::: [
           "y_comm theme expectations" >:: y_comm_theme;
           "positives and negatives" >:: counts;
           "headroom" >:: headroom;
         ]
         @ List.map shifted_case shifted)

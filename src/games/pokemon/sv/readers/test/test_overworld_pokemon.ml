(* Sv_readers.Overworld_pokemon over real frames: console A's hand drive across
   Area Zero's overworld (Scarlet, 2026-12-14), ten frames with the herd's
   Pokémon in view and thirteen with none, each also with its colours shifted
   nine ways as another capture card might show them. *)
open OUnit2
open Matchers
module Overworld_pokemon = Sv_readers.Overworld_pokemon

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)
let frames = fixture "overworld-pokemon"
let shifted = fixture "overworld-pokemon.shifted"
let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

(* A shift moves a blob's edge by a few pixels; with V >= 150 the shaded lower
   legs drop out on darker shifts so vertical bottom can move ~20 px. *)
let one_pokemon = (18., 22.)

(* Far off, which of the herd's small Pokémon reads as nearest changes with the
   shift: anywhere in the herd will do. *)
let herd_spread = (300., 45.)

(* Where the Pokémon nearest the player stands in each frame, in pixels of the
   1920x1080 frame, and how far off a reading may be; [None] for a frame with
   no Pokémon of the herd's colour. *)
let expected =
  [
    ("herd-far", Some ((1400., 460.), herd_spread));
    ("herd-mid", Some ((1535., 520.), one_pokemon));
    ("girafarig-alert", Some ((1395., 526.), one_pokemon));
    ("girafarig-by-stream", Some ((1817., 588.), one_pokemon));
    ("small-orange-near", Some ((1537., 744.), one_pokemon));
    ("girafarig-close-pair", Some ((461., 852.), one_pokemon));
    ("girafarig-at-edge", Some ((51., 638.), one_pokemon));
    ("none-overworld", None);
    ("none-crystal-tree-shade", None);
    ("none-venomoth-subtitle", None);
    ("none-cliff", None);
    ("none-stream-subtitle", None);
    ("none-in-stream", None);
    ("none-falling", None);
    ("none-warp-dialog", None);
    ("none-chansey-far", None);
    ("none-river-rocks", None);
    ("none-ledge-subtitle", None);
    ("none-ledge", None);
    ("none-boulder-shoulder", None);
  ]

(* A Girafarig whose box reaches into the minimap's corner reads as one blob
   with the minimap's ground, and a shift moves that blob's edges a long way. *)
let merged_with_minimap = (130., 100.)

(* Frames where a Pokémon must be seen at a place, whichever reads as nearest:
   straight ahead of the player, above the player's own box on the screen, and
   over the minimap's corner. *)
let standing =
  [
    ("girafarig-straight-ahead", ((998., 512.), one_pokemon));
    ("girafarig-ahead-far", ((1012., 431.), one_pokemon));
    ("girafarig-over-minimap", ((1712., 841.), merged_with_minimap));
  ]

let shifts = 9

let nearest probes =
  match Overworld_pokemon.sightings (measurements probes) with
  | [] -> None
  | s :: _ -> Some (Overworld_pokemon.feet s)

let feet_text = function
  | Some (x, y) -> Printf.sprintf "%.0f,%.0f" x y
  | None -> "none"

let close_to want got =
  match (want, got) with
  | None, None -> true
  | Some ((wx, wy), (tx, ty)), Some (gx, gy) ->
      Float.abs (wx -. gx) <= tx && Float.abs (wy -. gy) <= ty
  | _ -> false

let nearest_case path probes =
  let want = List.assoc (frame_name path) expected in
  let got = nearest probes in
  assert_bool
    (Printf.sprintf "%s: nearest at %s, expected %s" path (feet_text got)
       (feet_text (Option.map fst want)))
    (close_to want got)

let standing_case path probes want =
  let seen =
    List.map Overworld_pokemon.feet
      (Overworld_pokemon.sightings (measurements probes))
  in
  assert_bool
    (Printf.sprintf "%s: none of %s at %s" path
       (String.concat " " (List.map (fun p -> feet_text (Some p)) seen))
       (feet_text (Some (fst want))))
    (List.exists (fun p -> close_to (Some want) (Some p)) seen)

let frame_case (path, probes) =
  path >:: fun _ ->
  match List.assoc_opt (frame_name path) standing with
  | Some want -> standing_case path probes want
  | None -> nearest_case path probes

let every_frame_expected _ =
  let every = List.length expected + List.length standing in
  assert_that (List.length frames) (equal_to ~printer:string_of_int every);
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (shifts * every))

let nearest_first _ =
  let herd =
    List.assoc "herd-mid.jpg"
      (List.map (fun (p, m) -> (Filename.basename p, m)) frames)
  in
  let rows =
    List.map
      (fun s -> snd (Overworld_pokemon.feet s))
      (Overworld_pokemon.sightings (measurements herd))
  in
  assert_bool "several of the herd are seen" (List.length rows >= 4);
  assert_that rows (equal_to (List.sort (fun a b -> compare b a) rows))

let no_probe _ =
  assert_that
    (List.length (Overworld_pokemon.sightings (measurements [])))
    (equal_to ~printer:string_of_int 0);
  assert_that
    (List.length (Overworld_pokemon.cave_sightings (measurements [])))
    (equal_to ~printer:string_of_int 0)

let cave_probes_and_sightings _ =
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  let probes = Overworld_pokemon.cave_probes ~picture in
  assert_that (List.length probes) (equal_to ~printer:string_of_int 1);
  let cave_id = (List.hd probes).id in
  let blob : Wire.Blob_find.blob =
    {
      x = 400.;
      y = 500.;
      w = 80.;
      h = 90.;
      fill = 0.7;
      filter = 0;
      stray = Some 0.;
      score = None;
      overlap = None;
      ground = Some 0.5;
    }
  in
  let player_hair : Wire.Blob_find.blob =
    { blob with x = 990.; y = 580.; w = 45.; h = 42. }
  in
  let got =
    Overworld_pokemon.cave_sightings
      (measurements [ (cave_id, Wire.Find { blobs = [ blob; player_hair ] }) ])
  in
  assert_that (List.length got) (equal_to ~printer:string_of_int 1)

let blob ~x ~y ~w ~h ~ground : Wire.Blob_find.blob =
  {
    x;
    y;
    w;
    h;
    fill = 0.7;
    filter = 0;
    stray = Some 0.;
    score = None;
    overlap = None;
    ground = Some ground;
  }

let player_sprite_excluded_on_grass _ =
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  let probe_id = (List.hd (Overworld_pokemon.probes ~picture)).id in
  let hair_a = blob ~x:934. ~y:584. ~w:58. ~h:45. ~ground:0.34 in
  let hair_b = blob ~x:926. ~y:582. ~w:59. ~h:41. ~ground:0.38 in
  let off_player = blob ~x:400. ~y:500. ~w:80. ~h:90. ~ground:0.5 in
  let only_player =
    Overworld_pokemon.sightings
      (measurements [ (probe_id, Wire.Find { blobs = [ hair_a; hair_b ] }) ])
  in
  assert_that only_player is_empty;
  let mixed =
    Overworld_pokemon.sightings
      (measurements
         [ (probe_id, Wire.Find { blobs = [ hair_a; off_player; hair_b ] }) ])
  in
  assert_that
    (List.map Overworld_pokemon.feet mixed)
    (elements_are [ equal_to (440., 590.) ])

let cave_frames = fixture "cave-pokemon"
let cave_shifted = fixture "cave-pokemon.shifted"

let cave_expected =
  [
    ("chansey-cave", true);
    ("none-cave-tunnel", false);
    ("none-cave-path", false);
    ("none-grass-overworld", false);
  ]

let cave_frame_case (path, probes) =
  path >:: fun _ ->
  let want = List.assoc (frame_name path) cave_expected in
  let got = Overworld_pokemon.cave_sightings (measurements probes) <> [] in
  assert_that got (equal_to ~printer:string_of_bool want)

let every_cave_frame_expected _ =
  let every = List.length cave_expected in
  assert_that (List.length cave_frames) (equal_to ~printer:string_of_int every);
  assert_that (List.length cave_shifted)
    (equal_to ~printer:string_of_int (shifts * every))

let () =
  run_test_tt_main
    ("overworld_pokemon"
    >::: [
           "every frame has an expectation" >:: every_frame_expected;
           "frames" >::: List.map frame_case frames;
           "shifted frames" >::: List.map frame_case shifted;
           "every cave frame has an expectation" >:: every_cave_frame_expected;
           "cave frames" >::: List.map cave_frame_case cave_frames;
           "cave shifted frames" >::: List.map cave_frame_case cave_shifted;
           "the herd is listed nearest first" >:: nearest_first;
           "no probe, no sighting" >:: no_probe;
           "cave probes and sightings" >:: cave_probes_and_sightings;
           "player sprite is excluded from grass sightings"
           >:: player_sprite_excluded_on_grass;
         ])

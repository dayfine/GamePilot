(* Sv_readers.Meadow_pokemon over real frames: console A's hand drive across
   Area Zero's meadow (Scarlet, 2026-12-14), seven frames with the herd's
   Pokémon in view and thirteen with none, each also with its colours shifted
   nine ways as another capture card might show them. *)
open OUnit2
open Matchers
module Meadow_pokemon = Sv_readers.Meadow_pokemon

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)
let frames = fixture "meadow-pokemon"
let shifted = fixture "meadow-pokemon.shifted"
let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

(* A shift moves a blob's edge by a few pixels. *)
let one_pokemon = (12., 12.)

(* Far off, which of the herd's small Pokémon reads as nearest changes with the
   shift: anywhere in the herd will do. *)
let herd_spread = (300., 45.)

(* Where the Pokémon nearest the player stands in each frame, in pixels of the
   1920x1080 frame, and how far off a reading may be; [None] for a frame with
   no Pokémon of the herd's colour. *)
let expected =
  [
    ("herd-far", Some ((1400., 460.), herd_spread));
    ("herd-mid", Some ((1522., 538.), one_pokemon));
    ("girafarig-alert", Some ((1406., 544.), one_pokemon));
    ("girafarig-by-stream", Some ((1828., 602.), one_pokemon));
    ("small-orange-near", Some ((1537., 744.), one_pokemon));
    ("girafarig-close-pair", Some ((461., 852.), one_pokemon));
    ("girafarig-at-edge", Some ((51., 638.), one_pokemon));
    ("none-meadow", None);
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

let shifts = 9

let nearest probes =
  match Meadow_pokemon.sightings (measurements probes) with
  | [] -> None
  | s :: _ -> Some (Meadow_pokemon.feet s)

let feet_text = function
  | Some (x, y) -> Printf.sprintf "%.0f,%.0f" x y
  | None -> "none"

let close_to want got =
  match (want, got) with
  | None, None -> true
  | Some ((wx, wy), (tx, ty)), Some (gx, gy) ->
      Float.abs (wx -. gx) <= tx && Float.abs (wy -. gy) <= ty
  | _ -> false

let frame_case (path, probes) =
  path >:: fun _ ->
  let want = List.assoc (frame_name path) expected in
  let got = nearest probes in
  assert_bool
    (Printf.sprintf "%s: nearest at %s, expected %s" path (feet_text got)
       (feet_text (Option.map fst want)))
    (close_to want got)

let every_frame_expected _ =
  assert_that (List.length frames)
    (equal_to ~printer:string_of_int (List.length expected));
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (shifts * List.length expected))

let nearest_first _ =
  let herd =
    List.assoc "herd-mid.jpg"
      (List.map (fun (p, m) -> (Filename.basename p, m)) frames)
  in
  let rows =
    List.map
      (fun s -> snd (Meadow_pokemon.feet s))
      (Meadow_pokemon.sightings (measurements herd))
  in
  assert_bool "several of the herd are seen" (List.length rows >= 4);
  assert_that rows (equal_to (List.sort (fun a b -> compare b a) rows))

let no_probe _ =
  assert_that
    (List.length (Meadow_pokemon.sightings (measurements [])))
    (equal_to ~printer:string_of_int 0)

let () =
  run_test_tt_main
    ("meadow_pokemon"
    >::: [
           "every frame has an expectation" >:: every_frame_expected;
           "frames" >::: List.map frame_case frames;
           "shifted frames" >::: List.map frame_case shifted;
           "the herd is listed nearest first" >:: nearest_first;
           "no probe, no sighting" >:: no_probe;
         ])

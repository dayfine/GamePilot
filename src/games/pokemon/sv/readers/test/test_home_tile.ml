(* Sv_readers.Home_tile on HOME frames in two languages (images/home-tile,
   2026-12-17, each redacted to the band of the tiles and the cursor's strip
   above them), named by HOME's language: English (en-) at 1080p with the
   cursor on Scarlet and on LeafGreen (the row scrolled), and as a run saved
   them at 640x360 with the cursor on Scarlet, FireRed, Violet and Shield;
   Traditional Chinese (zh-hant-, another capture card) at 1080p with the cursor
   on Violet, Scarlet the tile beside it. The logo and HOME's title differ
   between the languages, the art above the logo does not. Each frame again with its colours shifted 9 ways
   (fixtures/home-tile.shifted.probes.jsonl). *)
open OUnit2
open Matchers
module Home_tile = Sv_readers.Home_tile

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frames = fixture "home-tile"
let shifted = fixture "home-tile.shifted"
let shifts = 9
let frame_name path = Filename.remove_extension (Filename.basename path)
let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

(* Frame, then whether the cursor is on Scarlet's tile and on Violet's. *)
let expected =
  [
    ("en-cursor-on-scarlet", (true, false));
    ("en-cursor-on-leafgreen", (false, false));
    ("en-640-cursor-on-scarlet", (true, false));
    ("en-640-cursor-on-firered", (false, false));
    ("en-640-cursor-on-violet", (false, true));
    ("en-640-cursor-on-shield", (false, false));
    ("zh-hant-cursor-on-violet", (false, true));
  ]

let reading probes =
  let m = measurements probes in
  (Home_tile.on_tile Scarlet m, Home_tile.on_tile Violet m)

let show (s, v) = Printf.sprintf "(scarlet %b, violet %b)" s v

let frame_case (path, probes) =
  path >:: fun _ ->
  match List.assoc_opt (frame_name path) expected with
  | None -> assert_failure ("no expectation for " ^ path)
  | Some want -> assert_that (reading probes) (equal_to ~printer:show want)

let counts _ =
  assert_that (List.length frames)
    (equal_to ~printer:string_of_int (List.length expected));
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (shifts * List.length expected))

let score probes id =
  match List.assoc_opt id probes with
  | Some (Wire.Template_ncc { score; _ }) -> score
  | _ -> Float.nan

(* The Traditional Chinese HOME's Scarlet tile, beside the cursor, scores as
   the English one's does under it: the art is the same in every language. *)
let zh_hant_scarlet _ =
  match
    List.find_opt
      (fun (p, _) -> frame_name p = "zh-hant-cursor-on-violet")
      frames
  with
  | None -> assert_failure "no zh-Hant frame"
  | Some (_, probes) ->
      let s = score probes (Home_tile.art_id Scarlet 1) in
      assert_bool
        (Printf.sprintf "Scarlet's art on tile 1 scores %.3f" s)
        (s >= Home_tile.min_score)

(* Headroom: under the cursor, the lowest score of the game's art on its own
   tile and the highest on another game's, over every frame and shift. *)
let headroom _ =
  let own = ref 1. and other = ref (-1.) in
  let note probes (g, on) =
    match Switch.Home_screen.cursor (measurements probes) with
    | None -> ()
    | Some k ->
        let x = score probes (Home_tile.art_id g k) in
        if on then own := Float.min !own x else other := Float.max !other x
  in
  List.iter
    (fun (path, probes) ->
      let s, v = List.assoc (frame_name path) expected in
      List.iter (note probes) [ (Home_tile.Scarlet, s); (Violet, v) ])
    (frames @ shifted);
  Printf.printf
    "Home_tile headroom: own tile %.3f at least, others %.3f at most (limit \
     %.2f)\n"
    !own !other Home_tile.min_score;
  assert_bool "own tile at the limit or above" (!own >= Home_tile.min_score);
  assert_bool "others under the limit" (!other < Home_tile.min_score)

let () =
  run_test_tt_main
    ("SV HOME tile"
    >::: [
           "frame counts" >:: counts;
           "zh-Hant Scarlet art" >:: zh_hant_scarlet;
           "headroom" >:: headroom;
         ]
         @ List.map frame_case frames
         @ List.map frame_case shifted)

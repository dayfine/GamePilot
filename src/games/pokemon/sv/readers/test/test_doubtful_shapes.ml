(* Sv_readers.Standout_pokemon.doubtful: on frames of our own console runs, and
   on made-up pieces in the subtitles' rows. *)
open OUnit2
open Matchers
module Standout = Sv_readers.Standout_pokemon

let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

let frames =
  Image_probe_fixtures.read_image_probes
    "fixtures/standout-pokemon.probes.jsonl"
  |> List.map (fun (path, probes) ->
         ( Filename.remove_extension (Filename.basename path),
           measurements probes ))

let feet (s : Sv_readers.Overworld_pokemon.sighting) =
  (s.x +. (s.w /. 2.), s.y +. s.h)

let near (x, y) = pair (float_equal ~epsilon:12. x) (float_equal ~epsilon:12. y)

let stand_at places =
  field (List.map feet) (elements_are (List.map near places))

(* A companion close by is no Pokémon, but something that stands there. *)
let companions_count _ =
  let penny = List.assoc "none-penny-near" frames in
  assert_that (Standout.sightings penny) is_empty;
  assert_that (Standout.doubtful penny) (stand_at [ (1314., 1080.) ])

(* A near Pokémon first, by its feet, a leg or its tail; the last is the
   player's own. The others are its other parts, a companion's or the player's
   shoes and a clump of leaves. *)
let near_pokemon =
  [
    ("raichu-downhill", [ (1494., 704.) ]);
    ( "girafarig-beside-player",
      [ (476., 714.); (1271., 972.); (1167., 916.); (613., 705.) ] );
    ("girafarig-tail-over-grass", [ (1100., 841.); (1302., 744.) ]);
    ("girafarig-downhill", [ (712., 770.); (324., 896.) ]);
    ( "masquerain-and-own-lycanroc",
      [ (1346., 1020.); (776., 735.); (837., 729.) ] );
  ]

let near_pokemon_count _ =
  List.iter
    (fun (name, places) ->
      assert_that (Standout.doubtful (List.assoc name frames)) (stand_at places))
    near_pokemon

let nothing_far_off _ =
  List.iter
    (fun name ->
      assert_that (Standout.doubtful (List.assoc name frames)) is_empty)
    [ "girafarig-shade-far"; "girafarig-charging"; "none-river" ]

(* Their places among the probe's filters. *)
let red_filter = 1
let pale_filter = 5

let piece ~filter ~x ~w ~h : Wire.Blob_find.blob =
  {
    filter;
    x;
    y = 800.;
    w;
    h;
    fill = 0.6;
    stray = None;
    score = None;
    overlap = None;
    ground = Some 0.8;
  }

let letters =
  List.init 12 (fun i ->
      piece ~filter:pale_filter
        ~x:(540. +. (20. *. float_of_int i))
        ~w:14. ~h:24.)

(* A piece no taller than a letter is dropped only where letters are. *)
let among_subtitles _ =
  let read ?(text = []) h =
    let red = piece ~filter:red_filter ~x:600. ~w:60. ~h in
    Standout.doubtful
      (measurements [ (Standout.probe_id, Wire.Find { blobs = red :: text }) ])
  in
  assert_that (read ~text:letters 36.) is_empty;
  assert_that (read ~text:letters 60.) (stand_at [ (630., 860.) ]);
  assert_that (read 36.) (stand_at [ (630., 836.) ])

let () =
  run_test_tt_main
    ("Sv_readers.Standout_pokemon.doubtful"
    >::: [
           "companions count" >:: companions_count;
           "near Pokémon count" >:: near_pokemon_count;
           "nothing far off" >:: nothing_far_off;
           "among subtitles" >:: among_subtitles;
         ])

(* The herd reader's perception score: Sv_readers.Overworld_pokemon over 160
   hand-labelled frames of console A's drive 4 across Area Zero's overworld
   (Scarlet, 2026-12-14; 16 clips, 2 labelled frames a second). Each label is
   a box with its kind (pokemon, companion, player, unsure), colour class and
   distance band in seconds of running (<1, 1-3, >3, unknown). A labelled
   Pokémon counts as seen when a sighting covers 30% of the smaller box; a
   sighting on no labelled Pokémon is false (one on an "unsure" label is not
   counted). The bars below are the avoidance design's perception metrics
   (docs/design/sv/SV-Wild-Pokemon-Avoidance.md): a reader change that drops
   under one fails here. *)
open OUnit2
module Overworld_pokemon = Sv_readers.Overworld_pokemon

type label = { kind : string; cls : string; band : string; box : float array }

let frames =
  Image_probe_fixtures.read_image_probes
    "fixtures/overworld-pokemon-perception.probes.jsonl"

let labels =
  let open Yojson.Safe.Util in
  let label j =
    {
      kind = to_string (member "kind" j);
      cls = to_string (member "cls" j);
      band = to_string (member "band" j);
      box = Array.of_list (List.map to_number (to_list (member "box" j)));
    }
  in
  List.map
    (fun (frame, ls) -> (frame, List.map label (to_list ls)))
    (to_assoc
       (Yojson.Safe.from_file
          "fixtures/overworld-pokemon-perception.labels.json"))

let frame_name path = Filename.remove_extension (Filename.basename path)
let herd_classes = [ "orange"; "yellow"; "red_orange" ]
let same_thing = 0.3

let overlaps (l : float array) (s : Overworld_pokemon.sighting) =
  let w = Float.min (l.(0) +. l.(2)) (s.x +. s.w) -. Float.max l.(0) s.x in
  let h = Float.min (l.(1) +. l.(3)) (s.y +. s.h) -. Float.max l.(1) s.y in
  let smaller = Float.min (l.(2) *. l.(3)) (s.w *. s.h) in
  w > 0. && h > 0. && w *. h >= same_thing *. smaller

type score = {
  seen : (string * int) list;  (** herd Pokémon seen, by band *)
  labelled : (string * int) list;  (** herd Pokémon labelled, by band *)
  false_sightings : int;
  frames : int;
}

let add band counts =
  let n = Option.value ~default:0 (List.assoc_opt band counts) in
  (band, n + 1) :: List.remove_assoc band counts

let score_frame acc (path, probes) =
  let sightings = Overworld_pokemon.sightings { seq = 1; t_ms = 0.; probes } in
  let ls = List.assoc (frame_name path) labels in
  let pokemon = List.filter (fun l -> l.kind = "pokemon") ls in
  let herd = List.filter (fun l -> List.mem l.cls herd_classes) pokemon in
  let seen_herd =
    List.filter (fun l -> List.exists (overlaps l.box) sightings) herd
  in
  let on_nothing s =
    (not (List.exists (fun l -> overlaps l.box s) pokemon))
    && not (List.exists (fun l -> l.kind = "unsure" && overlaps l.box s) ls)
  in
  {
    seen = List.fold_left (fun c l -> add l.band c) acc.seen seen_herd;
    labelled = List.fold_left (fun c l -> add l.band c) acc.labelled herd;
    false_sightings =
      acc.false_sightings + List.length (List.filter on_nothing sightings);
    frames = acc.frames + 1;
  }

let score =
  lazy
    (List.fold_left score_frame
       { seen = []; labelled = []; false_sightings = 0; frames = 0 }
       frames)

let recall s band =
  let get c = Option.value ~default:0 (List.assoc_opt band c) in
  (get s.seen, get s.labelled)

(* The bars: recall of herd-coloured Pokémon by distance band, and false
   sightings. Today's reader: 95%, 83%, 60%, 1 false in 160 frames. *)
let recall_bars = [ ("<1", 0.9); ("1-3", 0.8); (">3", 0.55) ]
let max_false_sightings = 3
let with_score f _ = f (Lazy.force score)

let recall_case (band, bar) =
  "herd Pokémon seen at " ^ band ^ " s"
  >:: with_score (fun s ->
          let seen, labelled = recall s band in
          let r = float_of_int seen /. float_of_int (max 1 labelled) in
          Printf.printf
            "overworld perception %s s: %d/%d (%.0f%%, bar %.0f%%)\n" band seen
            labelled (100. *. r) (100. *. bar);
          assert_bool
            (Printf.sprintf "%s s: %d/%d seen, under the bar of %.0f%%" band
               seen labelled (100. *. bar))
            (r >= bar))

let false_case =
  "false sightings"
  >:: with_score (fun s ->
          Printf.printf
            "overworld perception: %d false sightings in %d frames (bar %d)\n"
            s.false_sightings s.frames max_false_sightings;
          assert_bool
            (Printf.sprintf "%d false sightings in %d frames, over %d"
               s.false_sightings s.frames max_false_sightings)
            (s.false_sightings <= max_false_sightings))

let every_frame_labelled =
  "every frame labelled"
  >:: with_score (fun s ->
          assert_equal ~printer:string_of_int (List.length labels) s.frames)

let () =
  run_test_tt_main
    ("sv overworld pokemon perception"
    >::: every_frame_labelled :: false_case :: List.map recall_case recall_bars
    )

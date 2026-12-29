(* Sv_readers.Standout_cave over real frames of our own console runs through
   Area Zero's cave, with wild Pokémon in view, with none, and with the friends
   who walk along; each also with its colours shifted nine ways as another
   capture card might show them. *)
open OUnit2
open Matchers
module Standout = Sv_readers.Standout_pokemon

let cave = Sv_readers.Standout_cave.area
let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")
  |> List.map (fun (path, probes) ->
         (Filename.remove_extension path, measurements probes))

let frames = fixture "cave-pokemon"
let shifted = fixture "cave-pokemon.shifted"

(* Where the wild Pokémon that are read stand, nearest first, in pixels of the
   1920x1080 frame; [not_read] has the others. *)
let expected =
  [
    ("chansey-cave", [ (712., 777.) ]);
    ("dudunsparce-and-dugtrio-by-friends", [ (1516., 847.) ]);
    ("dudunsparce-far-tall-crystals", []);
    ("dudunsparce-near-huts", [ (301., 774.) ]);
    ("dugtrio-and-garganacl-by-nemona", [ (400., 573.); (584., 558.) ]);
    ("dugtrio-by-minimap", [ (1398., 951.) ]);
    ( "dugtrio-near",
      [ (1429., 930.); (693., 843.); (150., 635.); (1825., 606.) ] );
    ( "garganacl-and-dugtrio-beside",
      [ (1073., 875.); (468., 874.); (25., 696.); (1539., 672.) ] );
    ("garganacl-and-scream-tail-far", [ (459., 418.); (618., 357.) ]);
    ("garganacl-by-arven", [ (1081., 585.) ]);
    ("garganacl-far", [ (360., 552.) ]);
    ("garganacl-not-read-by-arven", []);
    ("garganacl-near-and-far", [ (669., 795.); (1071., 559.); (1084., 310.) ]);
    ("garganacl-under-crystals", [ (1265., 942.); (1062., 302.) ]);
    ("gible-pack-dark-passage", []);
    ("scream-tail-ahead", [ (689., 588.) ]);
    ( "scream-tail-garganacl-dudunsparce",
      [ (287., 642.); (593., 614.); (1278., 593.) ] );
    ("scream-tail-near-and-dust", [ (196., 1080.) ]);
    ("none-arven-near", []);
    ("none-boulders", []);
    ("none-cave-path", []);
    ("none-cave-tunnel", []);
    ("none-grass-overworld", []);
    ("none-hut-door", []);
    ("none-nemona-by-rock", []);
    ("none-nemona-cut-off", []);
    ("none-waterfalls", []);
  ]

(* In a battle the player's own Pokémon and the menu are read too. *)
let among_others =
  [ ("dugtrio-battle-garganacl-far", [ (1211., 582.); (848., 475.) ]) ]

(* Some wild Pokémon in these frames that are not read: blue, violet, grey,
   small, at the edge of a rule or touching a person. *)
let not_read =
  [
    ("dudunsparce-and-dugtrio-by-friends", [ (875., 815.) ]);
    ("dudunsparce-far-tall-crystals", [ (615., 447.) ]);
    ("dudunsparce-near-huts", [ (1688., 240.) ]);
    ("dugtrio-and-garganacl-by-nemona", [ (750., 512.) ]);
    ("dugtrio-battle-garganacl-far", [ (912., 487.); (590., 235.) ]);
    ("garganacl-and-dugtrio-beside", [ (1328., 545.); (1055., 465.) ]);
    ("garganacl-far", [ (720., 510.) ]);
    ("garganacl-near-and-far", [ (358., 455.) ]);
    ("garganacl-not-read-by-arven", [ (1114., 582.) ]);
    ("gible-pack-dark-passage", [ (450., 780.); (500., 785.); (612., 788.) ]);
    ("scream-tail-ahead", [ (958., 368.) ]);
    ("scream-tail-garganacl-dudunsparce", [ (1028., 572.) ]);
    ("scream-tail-near-and-dust", [ (792., 390.) ]);
  ]

let near (x, y) = pair (float_equal ~epsilon:12. x) (float_equal ~epsilon:12. y)

let feet m =
  List.map Sv_readers.Overworld_pokemon.feet (Standout.sightings cave m)

let read_in_its_place (name, places) =
  name >:: fun _ ->
  assert_that
    (feet (List.assoc name frames))
    (elements_are (List.map near places))

let close (x, y) (a, b) = Float.abs (x -. a) <= 12. && Float.abs (y -. b) <= 12.

let missing_from seen places =
  List.filter (fun place -> not (List.exists (close place) seen)) places

let read_among_others (name, places) =
  name >:: fun _ ->
  assert_that (missing_from (feet (List.assoc name frames)) places) is_empty

let every_frame_expected _ =
  let every = List.length expected + List.length among_others in
  assert_that frames (size_is every);
  assert_that shifted (size_is (9 * every))

(* Its box may end a little off: these have none that near. *)
let holds_none (name, places) =
  name >:: fun _ ->
  let seen = feet (List.assoc name frames) in
  let has (x, y) =
    List.exists
      (fun (a, b) -> Float.abs (x -. a) <= 40. && Float.abs (y -. b) <= 40.)
      seen
  in
  assert_that (List.filter has places) is_empty

(* A shifted frame whose Pokémon are not all read, or that has one more. *)
let shifted_differently () =
  List.filter_map
    (fun (path, m) ->
      let name = Filename.basename path and seen = feet m in
      let same =
        match List.assoc_opt name expected with
        | Some places ->
            missing_from seen places = [] && missing_from places seen = []
        | None -> missing_from seen (List.assoc name among_others) = []
      in
      if same then None else Some path)
    shifted

(* These read part of a friend, a crystal, a hut's door or wall or lit rock as a
   Pokémon, lose one, have a box's edge moved, or read a far Dugtrio too. *)
let known_wrong =
  [
    "bminus12/chansey-cave";
    "bminus12/dudunsparce-and-dugtrio-by-friends";
    "bminus12/dudunsparce-near-huts";
    "bminus12/dugtrio-and-garganacl-by-nemona";
    "bminus12/dugtrio-battle-garganacl-far";
    "bminus12/dugtrio-by-minimap";
    "bminus12/garganacl-by-arven";
    "bminus12/garganacl-near-and-far";
    "bminus12/garganacl-not-read-by-arven";
    "bminus12/garganacl-under-crystals";
    "bminus12/none-arven-near";
    "bminus12/none-hut-door";
    "bminus12/none-nemona-cut-off";
    "bminus12/none-waterfalls";
    "bminus12/scream-tail-near-and-dust";
    "bplus12/chansey-cave";
    "bplus12/dudunsparce-and-dugtrio-by-friends";
    "bplus12/dugtrio-and-garganacl-by-nemona";
    "bplus12/dugtrio-battle-garganacl-far";
    "bplus12/dugtrio-near";
    "bplus12/garganacl-by-arven";
    "bplus12/garganacl-near-and-far";
    "bplus12/garganacl-not-read-by-arven";
    "bplus12/garganacl-under-crystals";
    "bplus12/none-arven-near";
    "bright110/dugtrio-and-garganacl-by-nemona";
    "bright110/garganacl-near-and-far";
    "bright110/garganacl-under-crystals";
    "bright90/chansey-cave";
    "bright90/dugtrio-battle-garganacl-far";
    "bright90/garganacl-near-and-far";
    "bright90/garganacl-under-crystals";
    "gminus12/chansey-cave";
    "gminus12/dudunsparce-and-dugtrio-by-friends";
    "gminus12/dugtrio-and-garganacl-by-nemona";
    "gminus12/dugtrio-battle-garganacl-far";
    "gminus12/dugtrio-near";
    "gminus12/garganacl-and-dugtrio-beside";
    "gminus12/garganacl-by-arven";
    "gminus12/garganacl-near-and-far";
    "gminus12/garganacl-not-read-by-arven";
    "gminus12/scream-tail-garganacl-dudunsparce";
    "gplus12/chansey-cave";
    "gplus12/dudunsparce-and-dugtrio-by-friends";
    "gplus12/dudunsparce-near-huts";
    "gplus12/dugtrio-and-garganacl-by-nemona";
    "gplus12/dugtrio-battle-garganacl-far";
    "gplus12/garganacl-not-read-by-arven";
    "gplus12/garganacl-under-crystals";
    "gplus12/none-arven-near";
    "gplus12/none-hut-door";
    "gplus12/none-nemona-cut-off";
    "gplus12/none-waterfalls";
    "gplus12/scream-tail-garganacl-dudunsparce";
    "grey10/chansey-cave";
    "grey10/dudunsparce-and-dugtrio-by-friends";
    "grey10/dugtrio-battle-garganacl-far";
    "grey10/garganacl-near-and-far";
    "grey10/none-arven-near";
    "grey10/none-hut-door";
    "grey10/none-nemona-by-rock";
    "rminus12/chansey-cave";
    "rminus12/dugtrio-and-garganacl-by-nemona";
    "rminus12/dugtrio-battle-garganacl-far";
    "rminus12/scream-tail-near-and-dust";
    "rplus12/dudunsparce-near-huts";
    "rplus12/dugtrio-battle-garganacl-far";
    "rplus12/garganacl-near-and-far";
    "rplus12/none-hut-door";
    "rplus12/none-nemona-by-rock";
  ]

let shifts_change_these _ =
  assert_that
    (List.sort compare (shifted_differently ()))
    (equal_to ~printer:(String.concat "\n") known_wrong)

(* The share of a wild Pokémon's feet on the stone, the least of all that are
   read, against the bar it has to reach. *)
let headroom _ =
  let on_stone =
    List.concat_map
      (fun (name, places) ->
        Standout.sightings cave (List.assoc name frames)
        |> List.filter (fun s ->
               List.exists (close (Sv_readers.Overworld_pokemon.feet s)) places)
        |> List.map (fun (s : Sv_readers.Overworld_pokemon.sighting) -> s.grass))
      (expected @ among_others)
  in
  let least = List.fold_left Float.min 1. on_stone in
  Printf.printf
    "standout cave: %d of %d shifted frames as expected; headroom: least share \
     of a Pokémon's feet on the stone %.2f (the bar is 0.50)\n"
    (List.length shifted - List.length known_wrong)
    (List.length shifted) least;
  assert_that least (gt (module Float_ord) 0.5)

let no_probe _ =
  assert_that (Standout.sightings cave (measurements [])) is_empty

let () =
  run_test_tt_main
    ("standout_cave"
    >::: [
           "every frame has an expectation" >:: every_frame_expected;
           "wild Pokémon stand where they are"
           >::: List.map read_in_its_place expected;
           "wild Pokémon are among what is read"
           >::: List.map read_among_others among_others;
           "wild Pokémon it does not read" >::: List.map holds_none not_read;
           "colour shifts change these readings alone" >:: shifts_change_these;
           "headroom" >:: headroom;
           "no probe, no sighting" >:: no_probe;
         ])

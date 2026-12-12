(* Dex_needs: the living dex requirement's decoding, and FireRed's own
   requirement file. *)

open OUnit2
open Matchers
open Frlg_series

let ledger entries =
  `Assoc
    [
      ("format", `String "gamepilot-living-dex/1");
      ("game", `String "frlg");
      ( "needs",
        `List
          (List.map
             (fun (species, wanted) ->
               `Assoc
                 [
                   ("species", `String species);
                   ("wanted", `Int wanted);
                   ("why", `String "");
                   ("checkpoint", `String "");
                 ])
             entries) );
    ]

let decode json = Dex_needs.decode ~where:"" json

let show = function
  | Ok w ->
      String.concat "," (List.map (fun (s, n) -> Printf.sprintf "%s=%d" s n) w)
  | Error e -> "Error " ^ e

let is_error = function Ok _ -> false | Error _ -> true

let test_decode _ =
  assert_that
    (show (decode (ledger [ ("Shellder", 2); ("voltorb", 1) ])))
    (equal_to ~printer:Fun.id "shellder=2,voltorb=1");
  assert_bool "duplicate species"
    (is_error (decode (ledger [ ("ekans", 1); ("Ekans", 2) ])));
  assert_bool "wanted 0" (is_error (decode (ledger [ ("ekans", 0) ])));
  assert_bool "wrong format"
    (is_error
       (decode (`Assoc [ ("format", `String "x"); ("needs", `List []) ])))

let test_frlg_requirement _ =
  let wanted = Result.get_ok (Dex_needs.load ()) in
  assert_that (List.assoc_opt "shellder" wanted) (equal_to (Some 2));
  assert_that (List.assoc_opt "jigglypuff" wanted) (equal_to (Some 2))

let test_also _ =
  let line =
    `Assoc
      [
        ("format", `String "gamepilot-living-dex/1");
        ( "needs",
          `List
            [
              `Assoc
                [
                  ("species", `String "Horsea");
                  ("wanted", `Int 2);
                  ("also", `List [ `String "Seadra" ]);
                ];
            ] );
      ]
  in
  assert_that
    (Result.map
       (List.map (fun (l : Frlg_actions.Census_ledger.line) -> l.also))
       (Dex_needs.decode_lines ~where:"" line))
    (equal_to (Ok [ [ "seadra" ] ]))

let test_frlg_lines _ =
  let lines = Result.get_ok (Dex_needs.load_lines ()) in
  let also species =
    List.find_map
      (fun (l : Frlg_actions.Census_ledger.line) ->
        if l.species = species then Some l.also else None)
      lines
  in
  assert_that (also "dratini") (equal_to (Some [ "dragonair"; "dragonite" ]));
  assert_that (also "voltorb") (equal_to (Some []));
  assert_that
    (List.filter
       (fun (l : Frlg_actions.Census_ledger.line) ->
         l.also <> [] && l.wanted < 2)
       lines
    |> List.map (fun (l : Frlg_actions.Census_ledger.line) -> l.species))
    (equal_to ~printer:(String.concat ",") [])

module Ev = Frlg_actions.Evolve_catch

let test_evolve _ =
  let ledger = Result.get_ok (Dex_needs.load_ledger ()) in
  let paths species =
    List.find_map
      (fun (e : Dex_needs.entry) ->
        if e.line.species = species then Some e.paths else None)
      ledger
  in
  let gloom = { Ev.into = "gloom"; by = Level 21 } in
  assert_that (paths "oddish")
    (equal_to
       (Some
          [
            ("gloom", [ gloom ]);
            ( "vileplume",
              [ gloom; { into = "vileplume"; by = Stone "leaf-stone" } ] );
          ]));
  let bad =
    Yojson.Safe.from_string
      {|{"format": "gamepilot-living-dex/1", "needs": [{"species": "oddish",
         "wanted": 2, "evolve": [{"from": "gloom", "into": "vileplume",
         "stone": "leaf-stone"}]}]}|}
  in
  assert_bool "a step from a stage not reached"
    (is_error (Dex_needs.decode_ledger ~where:"" bad))

let one_line entry =
  Yojson.Safe.from_string
    ({|{"format": "gamepilot-living-dex/1", "needs": [|} ^ entry ^ "]}")

(* A trade evolution is a step of the sent stage's line; a held item outside
   the four FRLG trade items is an error. *)
let test_trade _ =
  let ledger = Result.get_ok (Dex_needs.load_ledger ()) in
  let entry species =
    List.find (fun (e : Dex_needs.entry) -> e.line.species = species) ledger
  in
  let haunter = entry "haunter" in
  assert_that
    (haunter.line.wanted, haunter.line.also, haunter.paths)
    (equal_to
       ( 2,
         [ "gengar" ],
         [ ("gengar", [ { Ev.into = "gengar"; by = Trade None } ]) ] ));
  let seadra = { Ev.into = "seadra"; by = Level 32 } in
  assert_that
    (List.assoc_opt "kingdra" (entry "horsea").paths)
    (equal_to
       (Some [ seadra; { into = "kingdra"; by = Trade (Some "dragon-scale") } ]));
  assert_bool "Gengar is Haunter's copy, not a line"
    (not
       (List.exists
          (fun (e : Dex_needs.entry) -> e.line.species = "gengar")
          ledger));
  assert_that
    (Ev.to_text (Option.get (List.assoc_opt "kingdra" (entry "horsea").paths)))
    (equal_to ~printer:Fun.id "seadra:32");
  let traded item =
    one_line
      ({|{"species": "onix", "wanted": 2, "also": ["steelix"], "evolve":
         [{"from": "onix", "into": "steelix", "trade": |}
     ^ item ^ "}]}")
  in
  assert_bool "metal-coat"
    (not
       (is_error (Dex_needs.decode_ledger ~where:"" (traded {|"metal-coat"|}))));
  assert_bool "an unknown trade item"
    (is_error (Dex_needs.decode_ledger ~where:"" (traded {|"oran-berry"|})));
  assert_bool "a stone and a trade"
    (is_error
       (Dex_needs.decode_ledger ~where:""
          (traded {|null, "stone": "moon-stone"|})))

(* "later": copies kept for evolutions only later games have, counted apart
   from "wanted"; [keep] is the line's species or one of its "also". *)
let test_later _ =
  let ledger g = Result.get_ok (Dex_needs.load_ledger ~game:g ()) in
  let total f g = List.fold_left (fun n e -> n + f e) 0 (ledger g) in
  let wanted (e : Dex_needs.entry) = e.line.wanted in
  assert_that
    (total wanted Dex_needs.Firered, total Dex_needs.wanted_with_later Firered)
    (equal_to (192, 205));
  assert_that
    ( total wanted Dex_needs.Leafgreen,
      total Dex_needs.wanted_with_later Leafgreen )
    (equal_to (193, 206));
  let swinub =
    List.find
      (fun (e : Dex_needs.entry) -> e.line.species = "swinub")
      (ledger Dex_needs.Firered)
  in
  assert_that
    (List.map (fun (l : Dex_needs.later) -> (l.keep, l.into)) swinub.later)
    (equal_to [ ("piloswine", "mamoswine") ]);
  assert_that (Dex_needs.wanted_with_later swinub) (equal_to 3);
  let later keep =
    one_line
      ({|{"species": "swinub", "wanted": 2, "also": ["piloswine"], "later":
         [{"keep": |}
     ^ keep ^ {|, "into": "mamoswine", "how": "Ancient Power"}]}|})
  in
  assert_bool "keep: an also stage"
    (not (is_error (Dex_needs.decode_ledger ~where:"" (later {|"Piloswine"|}))));
  assert_bool "keep: not in the line"
    (is_error (Dex_needs.decode_ledger ~where:"" (later {|"mamoswine"|})))

(* The National Dex's #152-#386 in the same file: each line evolving into a
   stage keeps a copy for it, and no stage is also a line. *)
let test_beyond_151 _ =
  let lines = Result.get_ok (Dex_needs.load_lines ()) in
  let line species =
    List.find_opt
      (fun (l : Frlg_actions.Census_ledger.line) -> l.species = species)
      lines
  in
  let also species =
    Option.map
      (fun (l : Frlg_actions.Census_ledger.line) -> l.also)
      (line species)
  in
  assert_that (List.length lines) (equal_to ~printer:string_of_int 152);
  assert_that (also "slugma") (equal_to (Some [ "magcargo" ]));
  assert_that (also "larvitar") (equal_to (Some [ "pupitar"; "tyranitar" ]));
  assert_bool "Magcargo is Slugma's copy, not a line" (line "magcargo" = None);
  assert_that
    (List.filter
       (fun (l : Frlg_actions.Census_ledger.line) ->
         l.wanted <= List.length l.also
         || List.exists (fun s -> line s <> None) l.also)
       lines
    |> List.map (fun (l : Frlg_actions.Census_ledger.line) -> l.species))
    (equal_to ~printer:(String.concat ",") [])

(* Either game may be run: a save wants its own game's version exclusives
   (by the line's own species or the one it evolves or breeds from) and the
   lines both games have, never the other game's. *)
let test_version_exclusives _ =
  let species game =
    List.map
      (fun (l : Frlg_actions.Census_ledger.line) -> l.species)
      (Result.get_ok (Dex_needs.load_lines ~game ()))
  in
  let firered = species Dex_needs.Firered
  and leafgreen = species Dex_needs.Leafgreen in
  let has name list = List.mem name list in
  assert_bool "FireRed wants Growlithe" (has "growlithe" firered);
  assert_bool "FireRed does not want Vulpix" (not (has "vulpix" firered));
  assert_bool "LeafGreen wants Vulpix" (has "vulpix" leafgreen);
  assert_bool "LeafGreen does not want Growlithe"
    (not (has "growlithe" leafgreen));
  assert_bool "Azurill is LeafGreen's, by Marill"
    (has "azurill" leafgreen && not (has "azurill" firered));
  assert_bool "Elekid is FireRed's, by Electabuzz"
    (has "elekid" firered && not (has "elekid" leafgreen));
  assert_bool "both want Pikachu"
    (has "pikachu" firered && has "pikachu" leafgreen);
  assert_that
    (List.length firered, List.length leafgreen)
    (equal_to (152 - 14, 152 - 17));
  let opts pairs =
    Result.get_ok
      (Run_options.check [ Frlg_actions.Census_ledger.game_declared ] pairs)
  in
  assert_bool "the game is FireRed when not given"
    (Dex_needs.game_of_options Run_options.none = Ok Dex_needs.Firered);
  assert_bool "--options game=leafgreen"
    (Dex_needs.game_of_options (opts [ ("game", "leafgreen") ])
    = Ok Dex_needs.Leafgreen);
  let bad =
    Yojson.Safe.from_string
      {|{"format": "gamepilot-living-dex/1", "needs": [{"species": "ekans",
         "wanted": 1, "only_in": "ruby"}]}|}
  in
  assert_bool "only_in names firered or leafgreen"
    (is_error (Dex_needs.decode_ledger ~where:"" bad))

let () =
  run_test_tt_main
    ("dex_needs"
    >::: [
           "decode" >:: test_decode;
           "FireRed's requirement" >:: test_frlg_requirement;
           "also: the evolutions a census counts as the line" >:: test_also;
           "FireRed's lines" >:: test_frlg_lines;
           "evolve: each stage's steps" >:: test_evolve;
           "evolve: a trade is a step of the sent stage's line" >:: test_trade;
           "later: copies for later games' evolutions" >:: test_later;
           "the National Dex beyond #151" >:: test_beyond_151;
           "only_in: each game's version exclusives" >:: test_version_exclusives;
         ])

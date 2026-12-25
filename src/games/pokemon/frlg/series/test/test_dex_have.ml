(* Dex_have: what a save has, from a census, kept and read back, and the
   requirement's lines it is short of. *)

open OUnit2
open Matchers
open Frlg_series
module E = Frlg_actions.Box_census_steps
module L = Frlg_actions.Census_ledger

let mon ?shiny slot species : E.entry =
  {
    box = 1;
    walked = 0;
    slot;
    position = slot;
    species = Some species;
    level = None;
    shiny;
  }

let census =
  [
    mon ~shiny:true 0 "horsea";
    mon ~shiny:true 1 "seadra";
    mon ~shiny:false 2 "voltorb";
    mon 3 "electrode";
  ]

let save = Census_cache.Console "5C63"

let have =
  Dex_have.of_entries ~save ~read_at:"2026-12-09T10:00:00Z"
    ~from:"runs/x/census.json" census

let lines : L.line list =
  [
    { species = "horsea"; wanted = 2; also = [ "seadra" ] };
    { species = "voltorb"; wanted = 1; also = [] };
    { species = "electrode"; wanted = 1; also = [] };
  ]

let short_printer l =
  String.concat ","
    (List.map
       (fun (s : Dex_have.short) ->
         Printf.sprintf "%s %d/%d" s.species s.have s.wanted)
       l)

let test_of_entries _ =
  assert_that have.shiny (equal_to [ ("horsea", 1); ("seadra", 1) ]);
  assert_that have.unchecked (equal_to 1);
  assert_that have.save (equal_to "console-5C63")

let test_round_trip _ =
  let dir = Filename.concat (Filename.temp_dir "dex_have_" "") "dex" in
  assert_that (Dex_have.load ~dir save) (equal_to (Ok None));
  assert_that (Dex_have.store ~dir save have) (equal_to (Ok ()));
  assert_that (Dex_have.path ~dir save)
    (equal_to ~printer:Fun.id (Filename.concat dir "console-5C63.have.json"));
  assert_that (Dex_have.load ~dir save) (equal_to (Ok (Some have)))

let test_bad_count _ =
  let json =
    match Dex_have.to_json have with
    | `Assoc fields ->
        `Assoc
          (List.map
             (fun (k, v) ->
               if k = "shiny" then (k, `Assoc [ ("horsea", `Int (-1)) ])
               else (k, v))
             fields)
    | j -> j
  in
  assert_that
    (Result.is_error (Dex_have.of_json ~where:"" json))
    (equal_to true)

(* A shiny Seadra counts toward Horsea's line, which lists it. *)
let test_short _ =
  assert_that
    (Dex_have.short lines have)
    (equal_to ~printer:short_printer
       [
         { species = "voltorb"; wanted = 1; have = 0 };
         { species = "electrode"; wanted = 1; have = 0 };
       ])

let () =
  run_test_tt_main
    ("dex_have"
    >::: [
           "of a census: shinies by their own species" >:: test_of_entries;
           "kept and read back" >:: test_round_trip;
           "a negative count is an error" >:: test_bad_count;
           "the lines short of their count" >:: test_short;
         ])

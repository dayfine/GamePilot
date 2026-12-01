(* Dex_needs: the needs ledger's decoding, where it sits beside a program's
   plans, and the dex collection's own ledger. *)

open OUnit2
open Matchers
open Frlg_series

let ledger entries =
  `Assoc
    [
      ("format", `String "gamepilot-dex-needs/1");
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

let test_path _ =
  let expected =
    Filename.concat (Filename.concat "a" "dex_collection") "needs.json"
  in
  let plans = Filename.concat (Filename.concat "a" "dex_collection") "plans" in
  assert_that
    (Dex_needs.path ~plan_dir:plans)
    (equal_to ~printer:Fun.id expected);
  assert_that
    (Dex_needs.path ~plan_dir:(plans ^ Filename.dir_sep))
    (equal_to ~printer:Fun.id expected)

let plan_dir program =
  Result.get_ok
    (Repo_io.Repo_files.require
       (Filename.concat "src/games/pokemon/frlg/programs" (program ^ "/plans")))

let test_dex_collection_ledger _ =
  let wanted =
    Result.get_ok (Dex_needs.load ~plan_dir:(plan_dir "dex_collection"))
  in
  assert_that (List.assoc_opt "shellder" wanted) (equal_to (Some 2));
  assert_that (List.assoc_opt "jigglypuff" wanted) (equal_to (Some 2));
  assert_that
    (show (Dex_needs.load ~plan_dir:(plan_dir "mail_glitch")))
    (equal_to ~printer:Fun.id "")

let test_also _ =
  let line =
    `Assoc
      [
        ("format", `String "gamepilot-dex-needs/1");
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

let test_dex_collection_lines _ =
  let lines =
    Result.get_ok (Dex_needs.load_lines ~plan_dir:(plan_dir "dex_collection"))
  in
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

let () =
  run_test_tt_main
    ("dex_needs"
    >::: [
           "decode" >:: test_decode;
           "path" >:: test_path;
           "dex collection ledger" >:: test_dex_collection_ledger;
           "also: the evolutions a census counts as the line" >:: test_also;
           "dex collection's lines" >:: test_dex_collection_lines;
         ])

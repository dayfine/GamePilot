(* Census_command: the dex collection's chain filtered by a census run (a
   fake series whose run logs the census as the real one's would), its
   generated plan, and a fresh census reused without a run. *)

open OUnit2
open Matchers
open Frlg_series
module E = Frlg_actions.Box_census_steps

let plan_dir =
  Result.get_ok
    (Repo_io.Repo_files.require
       "src/games/pokemon/frlg/programs/dex/collection/plans")

let options pairs =
  Result.get_ok
    (Run_options.check
       [
         {
           key = "target";
           value = One_of [ "everything"; "missing-on-dex"; "specific-list" ];
           presence = Default "everything";
           doc = "";
         };
         Frlg_actions.Census_ledger.census_declared;
         Frlg_actions.Unown_hunt.declared;
         Frlg_actions.Evolve_catch.declared;
         Frlg_actions.Evolve_catch.stage_declared;
         { key = "species"; value = Text; presence = Optional; doc = "" };
       ]
       pairs)

let mon ?shiny box slot species : E.entry =
  { box; walked = box; slot; position = slot; species = Some species; shiny }

(* Shiny Dratini, Dragonair and Dragonite: the Dratini line's three. *)
let census =
  [
    mon ~shiny:true 0 0 "dratini";
    mon ~shiny:true 0 1 "dragonair";
    mon ~shiny:true 0 2 "dragonite";
    mon ~shiny:false 0 3 "clefairy";
  ]

(* A census run: its record folder, the census's log lines in its story.log;
   how many ran. *)
let fake_series ?(census = census) runs_dir ran ~plan_dir:_ _ =
  incr ran;
  let name = Printf.sprintf "2026-11-30-00-box-census-testing-%d" !ran in
  let record = { Run_record.dir = Filename.concat runs_dir name; name } in
  Unix.mkdir record.dir 0o755;
  Out_channel.with_open_text (Run_record.path record "story.log") (fun oc ->
      List.iter
        (fun e ->
          output_string oc (Frlg_actions.Census_ledger.entry_line e ^ "\n"))
        census);
  Some record

let ids = [ "22-dratini"; "23-clefairy" ]

(* An mGBA start state in [runs_dir]: the census starts from a copy. *)
let start runs_dir =
  let path = Filename.concat runs_dir "22-dratini.start.ss" in
  if not (Sys.file_exists path) then
    Out_channel.with_open_bin path (fun oc -> output_string oc "state");
  Ok (Census_cache.Mgba_state path)

let filter ?(pairs = []) runs_dir ran =
  Census_command.filter ~cache_dir:runs_dir ~plan_dir ~options:(options pairs)
    ~run_series:(fake_series runs_dir ran) (start runs_dir) ids

(* The Unown checkpoint kept, on a save whose only Unown is the shiny A in the
   living dex's slot (Box 5 position 27). *)
let unown_kept pairs =
  let runs = Filename.temp_dir "census_runs_" "" in
  let census = [ mon ~shiny:true 5 27 "unown" ] in
  Census_command.filter ~cache_dir:runs ~plan_dir ~options:(options pairs)
    ~run_series:(fake_series ~census runs (ref 0))
    (start runs) [ "100-unown" ]
  |> Result.map (List.map fst)

let unown_wanted name pairs kept =
  name >:: fun _ -> assert_that (unown_kept pairs) (equal_to (Ok kept))

(* A kept checkpoint and the evolve option its copy runs with. *)
let evolve_of (id, o) = (id, Run_options.find o "evolve")

(* The stage a named species' only copy is stored as; no census is run. *)
let stage_kept pairs =
  let runs = Filename.temp_dir "census_runs_" "" in
  let named = [ ("target", "specific-list"); ("species", "clefairy") ] in
  filter ~pairs:(named @ pairs) runs (ref 0)
  |> Result.map (List.map (fun (id, o) -> (id, Run_options.find o "stage")))

let stage_is name pairs stage =
  name >:: fun _ ->
  assert_that (stage_kept pairs) (equal_to (Ok [ ("23-clefairy", Some stage) ]))

let cases =
  [
    stage_is "a named species with no stage: its first" [] "clefairy";
    stage_is "a named species and stage: that stage"
      [ ("stage", "clefable"); ("evolve", "clefable:moon-stone") ]
      "clefable";
    unown_wanted "a stored A: the hunt with no letter is met" [] [];
    unown_wanted "a stored A: another letter's hunt is still wanted"
      [ ("letter", "?") ]
      [ "100-unown" ];
    unown_wanted "so it is with target=missing-on-dex"
      [ ("target", "missing-on-dex"); ("letter", "?") ]
      [ "100-unown" ];
    unown_wanted "a stored A: the A's own hunt is met" [ ("letter", "a") ] [];
    ( "a Switch with no console id: an error, no census" >:: fun _ ->
      let ran = ref 0 in
      let runs = Filename.temp_dir "census_runs_" "" in
      let result =
        Census_command.filter ~cache_dir:runs ~plan_dir ~options:(options [])
          ~run_series:(fake_series runs ran)
          (Error "the box census needs the console's id") ids
      in
      assert_that (result, !ran) (pair is_error (equal_to 0)) );
    ( "the census run's folder keeps census.json" >:: fun _ ->
      let runs = Filename.temp_dir "census_runs_" "" in
      ignore
        (filter runs (ref 0) : ((string * Run_options.t) list, string) result);
      assert_that
        (Sys.file_exists
           (Filename.concat
              (Filename.concat runs "2026-11-30-00-box-census-testing-1")
              Frlg_actions.Census_ledger.file_name))
        (equal_to true) );
    ( "the census keeps what the save has, by species" >:: fun _ ->
      let runs = Filename.temp_dir "census_runs_" "" in
      ignore
        (filter runs (ref 0) : ((string * Run_options.t) list, string) result);
      let save = Result.get_ok (start runs) in
      let have = Dex_have.load ~dir:(Filename.concat runs "dex") save in
      assert_that
        (Result.map (Option.map (fun (h : Dex_have.t) -> h.shiny)) have)
        (equal_to
           (Ok (Some [ ("dragonair", 1); ("dragonite", 1); ("dratini", 1) ])))
    );
    ( "the census's shinies skip a line that has its count; a line short of \
       two gets its checkpoint twice, the second copy evolved"
    >:: fun _ ->
      let runs = Filename.temp_dir "census_runs_" "" in
      assert_that
        (Result.map (List.map evolve_of) (filter runs (ref 0)))
        (equal_to
           (Ok
              [
                ("23-clefairy", None);
                ("23-clefairy", Some "clefable:moon-stone");
              ])) );
    ( "census=reuse: the fresh census, no run" >:: fun _ ->
      let runs = Filename.temp_dir "census_runs_" "" and ran = ref 0 in
      ignore (filter runs ran : ((string * Run_options.t) list, string) result);
      let kept = filter ~pairs:[ ("census", "reuse") ] runs ran in
      assert_that
        (Result.map (List.map fst) kept, !ran)
        (equal_to (Ok [ "23-clefairy"; "23-clefairy" ], 1)) );
    ( "target=specific-list: no census" >:: fun _ ->
      let runs = Filename.temp_dir "census_runs_" "" and ran = ref 0 in
      ignore
        (filter ~pairs:[ ("target", "specific-list") ] runs ran
          : ((string * Run_options.t) list, string) result);
      assert_that !ran (equal_to 0) );
    ( "a program with no census option: its own target, kept, no census"
    >:: fun _ ->
      let runs = Filename.temp_dir "census_runs_" "" and ran = ref 0 in
      let gift_options =
        Result.get_ok
          (Run_options.check
             [
               {
                 key = "target";
                 value = One_of [ "hitmonchan"; "omanyte" ];
                 presence = Optional;
                 doc = "";
               };
             ]
             [ ("target", "omanyte") ])
      in
      let kept =
        Census_command.filter ~cache_dir:runs ~plan_dir ~options:gift_options
          ~run_series:(fake_series runs ran) (start runs) ids
      in
      assert_that (Result.map (List.map fst) kept, !ran) (equal_to (Ok ids, 0))
    );
    ( "the generated plan reads as a checkpoint plan" >:: fun _ ->
      let dir = Filename.temp_dir "census_plan_" "" in
      Yojson.Safe.to_file
        (Filename.concat dir (Census_command.id ^ Plan_dir.plan_suffix))
        (Census_command.plan [] [ "dratini" ]);
      assert_that
        (Result.is_ok (Plan_dir.load_plan ~plan_dir:dir Census_command.id))
        (equal_to true) );
  ]

let () = run_test_tt_main ("census command" >::: cases)

(* Census_command: the dex collection's chain filtered by a census run (a
   fake series that keeps a census file as the real one's run would), its
   generated plan, and a fresh census reused without a run. *)

open OUnit2
open Matchers
open Frlg_series
module E = Frlg_actions.Box_census_steps

let plan_dir =
  Result.get_ok
    (Repo_io.Repo_files.require
       "src/games/pokemon/frlg/programs/dex_collection/plans")

let options pairs =
  Result.get_ok
    (Run_options.check
       [
         {
           key = "target";
           value = One_of [ "everything"; "specific-list" ];
           presence = Default "everything";
           doc = "";
         };
         Frlg_actions.Census_ledger.census_declared;
       ]
       pairs)

let mon ?shiny box slot species : E.entry =
  { box; slot; species = Some species; shiny }

(* Shiny Dratini, Dragonair and Dragonite: the Dratini line's three. *)
let census =
  [
    mon ~shiny:true 0 0 "dratini";
    mon ~shiny:true 0 1 "dragonair";
    mon ~shiny:true 0 2 "dragonite";
    mon ~shiny:false 0 3 "clefairy";
  ]

(* A census run: its record folder with the census file; how many ran. *)
let fake_series runs_dir ran ~plan_dir:_ _ =
  incr ran;
  let dir = Filename.concat runs_dir "2026-11-30-00-box-census-testing-1" in
  if not (Sys.file_exists dir) then Unix.mkdir dir 0o755;
  Yojson.Safe.to_file
    (Filename.concat dir Frlg_actions.Census_ledger.file_name)
    (Frlg_actions.Census_ledger.to_census_json census);
  0

let ids = [ "22-switch-dratini"; "23-switch-clefairy" ]

(* An mGBA start state in [runs_dir]: the census starts from a copy. *)
let start runs_dir =
  let path = Filename.concat runs_dir "22-switch-dratini.start.ss" in
  if not (Sys.file_exists path) then
    Out_channel.with_open_bin path (fun oc -> output_string oc "state");
  Census_cache.Mgba_state path

let filter ?(pairs = []) runs_dir ran =
  Census_command.filter ~cache_dir:runs_dir ~plan_dir ~options:(options pairs)
    ~runs_dir ~run_series:(fake_series runs_dir ran) (start runs_dir) ids

let cases =
  [
    ( "the census's shinies skip a line that has its count" >:: fun _ ->
      let runs = Filename.temp_dir "census_runs_" "" in
      assert_that
        (filter runs (ref 0))
        (equal_to
           ~printer:(function Ok l -> String.concat "," l | Error e -> e)
           (Ok [ "23-switch-clefairy" ])) );
    ( "census=reuse: the fresh census, no run" >:: fun _ ->
      let runs = Filename.temp_dir "census_runs_" "" and ran = ref 0 in
      ignore (filter runs ran : (string list, string) result);
      let kept = filter ~pairs:[ ("census", "reuse") ] runs ran in
      assert_that (kept, !ran) (equal_to (Ok [ "23-switch-clefairy" ], 1)) );
    ( "target=specific-list: no census" >:: fun _ ->
      let runs = Filename.temp_dir "census_runs_" "" and ran = ref 0 in
      ignore
        (filter ~pairs:[ ("target", "specific-list") ] runs ran
          : (string list, string) result);
      assert_that !ran (equal_to 0) );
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

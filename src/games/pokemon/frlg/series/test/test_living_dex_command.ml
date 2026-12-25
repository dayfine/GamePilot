(* Living_dex_command: multi-batch planning, kept census updated after each
   saved batch, failure before save preserves census and removes pending.json,
   and stale pending.json forces a fresh census. *)

open OUnit2
open Matchers
open Frlg_series
module E = Frlg_actions.Box_census_steps
module L = Frlg_actions.Census_ledger

let options pairs =
  Result.get_ok
    (Run_options.check
       [
         {
           key = "batch";
           value = Int_range (1, 30);
           presence = Default "10";
           doc = "";
         };
         L.census_declared;
       ]
       pairs)

let mon ?(shiny = Some true) box pos species : E.entry =
  {
    box;
    walked = box;
    slot = pos;
    position = pos;
    species = Some species;
    level = None;
    shiny;
  }

let initial_entries =
  [ mon 14 0 "bulbasaur"; mon 14 1 "ivysaur"; mon 14 2 "venusaur" ]

(* Fake for the live 00-box-census series run: writes a synthetic story.log
   with [initial_entries] into a fresh run folder and increments [ran]. *)
let fake_census runs_dir ran ~plan_dir:_ _ =
  incr ran;
  let name = Printf.sprintf "2026-12-01-00-box-census-testing-%d" !ran in
  let record = { Run_record.dir = Filename.concat runs_dir name; name } in
  Unix.mkdir record.dir 0o755;
  Out_channel.with_open_text (Run_record.path record "story.log") (fun oc ->
      List.iter
        (fun e -> output_string oc (L.entry_line e ^ "\n"))
        initial_entries);
  Some record

(* Fake for the live 01-organize batch series run: increments [batches] and
   returns [exit_code] without driving a daemon or saving in-game. *)
let fake_batch ~exit_code batches ~plan_dir:_ _ =
  incr batches;
  exit_code

let show_res = function
  | Ok n -> Printf.sprintf "Ok %d" n
  | Error e -> "Error " ^ e

let show_triple (r, c, b) =
  Printf.sprintf "(%s, census=%d, batches=%d)" (show_res r) c b

let show_pair (r, c) = Printf.sprintf "(%s, census=%d)" (show_res r) c

let show_slots xs =
  "["
  ^ String.concat "; "
      (List.map (fun (b, p) -> Printf.sprintf "(%d,%d)" b p) xs)
  ^ "]"

(* The time_limit_s of a batch plan's one event, of [n] moves. *)
let batch_time_limit n =
  let move i : Frlg_actions.Living_dex_plan.move =
    { from = { box = 14; pos = i }; to_ = { box = 8; pos = i }; species = "x" }
  in
  let open Yojson.Safe.Util in
  Living_dex_command.plan ~intake_box:None (List.init n move)
  |> member "checkpoint" |> member "events" |> index 0 |> member "time_limit_s"
  |> to_int

let limit_cases =
  [
    ( "a 10-move batch's limit: 45 s a move" >:: fun _ ->
      assert_that (batch_time_limit 10) (equal_to ~printer:string_of_int 450) );
    ( "a 2-move batch's limit: the engine's default" >:: fun _ ->
      assert_that (batch_time_limit 2) (equal_to ~printer:string_of_int 420) );
  ]

let cases =
  [
    ( "runs 3 moves in 2 batches of 2 and updates kept census" >:: fun _ ->
      let dir = Filename.temp_dir "living_dex_" "" in
      let save = Census_cache.Console "console-b" in
      let census_ran = ref 0 in
      let batches = ref 0 in
      let res =
        Living_dex_command.run ~cache_dir:dir
          ~options:(options [ ("batch", "2") ])
          ~run_census:(fake_census dir census_ran)
          ~run_batch:(fake_batch ~exit_code:0 batches)
          (Ok save)
      in
      assert_that
        (res, !census_ran, !batches)
        (equal_to ~printer:show_triple (Ok 0, 1, 2));
      assert_that
        (Sys.file_exists (Census_cache.pending_path ~dir save))
        (equal_to ~printer:string_of_bool false);
      let kept =
        Result.get_ok
          (Census_cache.load (Option.get (Census_cache.fresh ~dir save)))
      in
      assert_that
        (List.map (fun (e : E.entry) -> (e.box, e.position)) kept)
        (equal_to ~printer:show_slots [ (8, 0); (8, 1); (8, 2) ]) );
    ( "stale pending.json forces a fresh census even with census=reuse"
    >:: fun _ ->
      let dir = Filename.temp_dir "living_dex_pending_" "" in
      let save = Census_cache.Console "console-b" in
      ignore
        (Census_cache.store ~dir save (L.to_census_json initial_entries)
          : (unit, string) result);
      Out_channel.with_open_text (Census_cache.pending_path ~dir save)
        (fun oc -> output_string oc "{\"moves\":[]}");
      let census_ran = ref 0 in
      let res =
        Living_dex_command.run ~cache_dir:dir
          ~options:(options [ ("census", "reuse") ])
          ~run_census:(fake_census dir census_ran)
          ~run_batch:(fake_batch ~exit_code:0 (ref 0))
          (Ok save)
      in
      assert_that (res, !census_ran) (equal_to ~printer:show_pair (Ok 0, 1)) );
    ( "failed batch cleans pending.json and stops" >:: fun _ ->
      let dir = Filename.temp_dir "living_dex_fail_" "" in
      let save = Census_cache.Console "console-b" in
      let census_ran = ref 0 in
      let res =
        Living_dex_command.run ~cache_dir:dir ~options:(options [])
          ~run_census:(fake_census dir census_ran)
          ~run_batch:(fake_batch ~exit_code:1 (ref 0))
          (Ok save)
      in
      assert_that res (equal_to ~printer:show_res (Ok 1));
      assert_that
        (Sys.file_exists (Census_cache.pending_path ~dir save))
        (equal_to ~printer:string_of_bool false) );
  ]

let () = run_test_tt_main ("living dex command" >::: limit_cases @ cases)

(* Census_cache: a save's kept census is fresh until a checkpoint passes on
   that save. Runs in a temporary folder. *)

open OUnit2
open Matchers
open Frlg_series

(* A tick, so the next file's time is later than the last one's. *)
let tick () = Unix.sleepf 0.02
let with_config f = f (Filename.temp_dir "census_cache_" "")

let census dir =
  let file = Filename.concat dir "census.json" in
  Out_channel.with_open_text file (fun oc -> output_string oc "{}");
  file

let save = Census_cache.Console "console-b"
let is_fresh dir = Option.is_some (Census_cache.fresh ~dir save)

let cases =
  [
    ( "no census kept: none fresh" >:: fun _ ->
      with_config (fun dir -> assert_that (is_fresh dir) (equal_to false)) );
    ( "kept after the last pass: fresh" >:: fun _ ->
      with_config (fun dir ->
          Census_cache.mark_pass ~dir save;
          tick ();
          Census_cache.store ~dir save ~census_file:(census dir);
          assert_that (is_fresh dir) (equal_to true)) );
    ( "a pass after it: out of date" >:: fun _ ->
      with_config (fun dir ->
          Census_cache.store ~dir save ~census_file:(census dir);
          tick ();
          Census_cache.mark_pass ~dir save;
          assert_that (is_fresh dir) (equal_to false)) );
    ( "another save's pass leaves it fresh" >:: fun _ ->
      with_config (fun dir ->
          Census_cache.store ~dir save ~census_file:(census dir);
          tick ();
          Census_cache.mark_pass ~dir (Console "console-a");
          assert_that (is_fresh dir) (equal_to true)) );
  ]

let () = run_test_tt_main ("census cache" >::: cases)

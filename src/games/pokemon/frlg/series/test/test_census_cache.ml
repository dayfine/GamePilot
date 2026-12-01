(* Census_cache: a save's kept census is fresh until a checkpoint passes on
   that save. Runs in a temporary folder. *)

open OUnit2
open Matchers
open Frlg_series

let save = Census_cache.Console "console-b"

(* A tick, so the next file's time is later than the last one's. *)
let tick () = Unix.sleepf 0.02
let with_config f = f (Filename.temp_dir "census_cache_" "")
let store dir = ignore (Census_cache.store ~dir save (`Assoc []) : _ result)
let mark dir s = ignore (Census_cache.mark_pass ~dir s : _ result)
let is_fresh dir = Option.is_some (Census_cache.fresh ~dir save)

let cases =
  [
    ( "no census kept: none fresh" >:: fun _ ->
      with_config (fun dir -> assert_that (is_fresh dir) (equal_to false)) );
    ( "kept after the last pass: fresh" >:: fun _ ->
      with_config (fun dir ->
          mark dir save;
          tick ();
          store dir;
          assert_that (is_fresh dir) (equal_to true)) );
    ( "a pass after it: out of date" >:: fun _ ->
      with_config (fun dir ->
          store dir;
          tick ();
          mark dir save;
          assert_that (is_fresh dir) (equal_to false)) );
    ( "another save's pass leaves it fresh" >:: fun _ ->
      with_config (fun dir ->
          store dir;
          tick ();
          mark dir (Console "console-a");
          assert_that (is_fresh dir) (equal_to true)) );
  ]

let () = run_test_tt_main ("census cache" >::: cases)

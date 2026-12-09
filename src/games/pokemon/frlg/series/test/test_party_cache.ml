(* Party_cache: the kept party round-trips, is fresh until a checkpoint passes
   on the save, and tells a read which members to take from it. Runs in a
   temporary folder. *)

open OUnit2
open Matchers
open Frlg_series

let save = Census_cache.Console "console-b"
let tick () = Unix.sleepf 0.02
let with_config f = f (Filename.temp_dir "party_cache_" "")

let member slot species : Room_policy.member =
  { slot; species; level = Some 100; moves = Some [ "spore"; "cut" ] }

let kept =
  {
    Party_cache.run = "2026-12-09-37-switch-weedle-testing-1";
    members = [ member 1 "parasect"; member 2 "blastoise" ];
  }

let unread_level =
  {
    Party_cache.run = "r";
    members = [ { (member 1 "eevee") with level = None; moves = None } ];
  }

let ok = function Ok v -> v | Error e -> assert_failure e
let runs = Option.map (fun (t : Party_cache.t) -> t.run)
let run_is = equal_to ~printer:(Option.value ~default:"none")

let use_name = function
  | Party_cache.All_kept l -> Printf.sprintf "all %d" (List.length l)
  | Read_after l -> Printf.sprintf "after %d" (List.length l)
  | Read_all why -> "all: " ^ why

let cases =
  [
    ( "the JSON round-trips, unread level and moves too" >:: fun _ ->
      List.iter
        (fun t ->
          assert_that
            (Party_cache.of_json ~where:"" (Party_cache.to_json t))
            (is_ok_and_holds (equal_to t)))
        [ kept; unread_level ] );
    ( "kept and no pass since: fresh" >:: fun _ ->
      with_config (fun dir ->
          ok (Census_cache.mark_pass ~dir save);
          tick ();
          ok (Party_cache.store ~dir save kept);
          assert_that
            (runs (ok (Party_cache.fresh ~dir save)))
            (run_is (Some kept.run))) );
    ( "a pass after it: not fresh" >:: fun _ ->
      with_config (fun dir ->
          ok (Party_cache.store ~dir save kept);
          tick ();
          ok (Census_cache.mark_pass ~dir save);
          assert_that (runs (ok (Party_cache.fresh ~dir save))) (run_is None))
    );
    ( "dropped: none" >:: fun _ ->
      with_config (fun dir ->
          ok (Party_cache.store ~dir save kept);
          ok (Party_cache.drop ~dir save);
          ok (Party_cache.drop ~dir save);
          assert_that (runs (ok (Party_cache.fresh ~dir save))) (run_is None))
    );
    ( "another save's party is not this one's" >:: fun _ ->
      with_config (fun dir ->
          ok (Party_cache.store ~dir (Census_cache.Console "console-a") kept);
          assert_that (runs (ok (Party_cache.fresh ~dir save))) (run_is None))
    );
    ( "the count picks what to read" >:: fun _ ->
      let name = equal_to ~printer:Fun.id in
      assert_that (use_name (Party_cache.use kept ~count:2)) (name "all 2");
      assert_that (use_name (Party_cache.use kept ~count:4)) (name "after 2");
      assert_that
        (use_name (Party_cache.use kept ~count:1))
        (name "all: 2 members known, the party shows 1");
      assert_that
        (use_name (Party_cache.use { kept with members = [] } ~count:3))
        (name "all: no member known") );
    ( "the log names the slots and the run" >:: fun _ ->
      assert_that
        (Party_cache.describe kept)
        (equal_to ~printer:Fun.id
           "slots 1-2 from the cache (run \
            2026-12-09-37-switch-weedle-testing-1)") );
  ]

let () = run_test_tt_main ("party cache" >::: cases)

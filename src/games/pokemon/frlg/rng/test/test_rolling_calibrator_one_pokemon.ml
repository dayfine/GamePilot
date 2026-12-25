(* Rolling_calibrator.record with [one_pokemon]: a miss that names its seed row
   but fits several advances (Unown) moves the boot offset alone. *)

open OUnit2
open Matchers
open Frlg_rng
module RC = Rolling_calibrator

(* The offsets the misses aimed with. *)
let boot = 750
let ingame = -11
let csf = 1.0

(* One seed row late, on one of four advances. *)
let run_hits = [ (1, -4); (1, 6); (1, 8); (1, 20) ]

let record ?one_pokemon ?(boot = boot) cal hits =
  RC.record ?one_pokemon cal ~used_boot_offset_ms:boot
    ~used_ingame_offset:ingame ~used_csf_offset:csf ~hits

let decided = function
  | RC.Updated { state; estimate; attempts } -> (state, estimate, attempts)
  | Nothing_matched -> assert_failure "nothing matched"
  | Tied _ -> assert_failure "tied"

let int = equal_to ~printer:string_of_int
let float = equal_to ~printer:string_of_float
let one_frame_ms = 17

let tests =
  [
    ( "the seed is corrected, the in-game and CSF offsets stay" >:: fun _ ->
      let _, e, attempts =
        decided (record ~one_pokemon:true RC.empty run_hits)
      in
      assert_that e.boot_offset_ms (int (boot - one_frame_ms));
      assert_that e.ingame_offset (int ingame);
      assert_that e.csf_offset (float csf);
      assert_that attempts (int 1) );
    ( "a run beside the target does not flip the parity" >:: fun _ ->
      let _, e, _ =
        decided (record ~one_pokemon:true RC.empty [ (0, -1); (0, 1) ])
      in
      assert_that e.csf_offset (float csf) );
    ( "the miss keeps every advance, and none waits as uncertain" >:: fun _ ->
      let state, _, _ = decided (record ~one_pokemon:true RC.empty run_hits) in
      assert_that
        (List.map
           (fun (s : RC.sample) -> List.length s.candidates)
           (RC.samples state))
        (equal_to [ List.length run_hits ]);
      assert_that (RC.uncertain_count state) (int 0) );
    ( "a later miss of one advance corrects both" >:: fun _ ->
      let state, e, _ = decided (record ~one_pokemon:true RC.empty run_hits) in
      let _, e, _ = decided (record ~boot:e.boot_offset_ms state [ (0, 8) ]) in
      assert_that e.boot_offset_ms (int (boot - one_frame_ms));
      assert_that e.ingame_offset (int (ingame - 8)) );
    ( "one advance is an ordinary miss" >:: fun _ ->
      let _, e, _ = decided (record ~one_pokemon:true RC.empty [ (1, 6) ]) in
      assert_that e.ingame_offset (int (ingame - 6)) );
    ( "several Pokémon still tie" >:: fun _ ->
      match record RC.empty run_hits with
      | RC.Tied state -> assert_that (RC.uncertain_count state) (int 1)
      | Updated _ | Nothing_matched -> assert_failure "expected a tie" );
  ]

let () = run_test_tt_main ("rolling calibrator, one Pokémon" >::: tests)

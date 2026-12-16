(* Rolling_calibrator's scores hold only the window's misses (max_history),
   so misses from an earlier session leave the grid as they leave the window. *)

open OUnit2
open Matchers
open Frlg_rng
module RC = Rolling_calibrator

(* [n] misses of one state each, aimed at 0 / 0 and landing [frames] seed rows
   late, the k-th [k] advances late (so no two read alike); a window of 3. *)
let misses ?(cal = RC.create ~max_history:3 ()) n ~frames =
  let one c k =
    match
      RC.record c ~used_boot_offset_ms:0 ~used_ingame_offset:0
        ~used_csf_offset:0.0
        ~hits:[ (frames, k) ]
    with
    | RC.Updated { state; _ } -> state
    | Nothing_matched | Tied _ -> c
  in
  List.fold_left one cal (List.init n Fun.id)

let scored cal = List.length (Rng_offset_scores.misses (RC.scores cal))
let int = equal_to ~printer:string_of_int

let tests =
  [
    ( "the scores keep no more misses than the window" >:: fun _ ->
      assert_that (scored (misses 5 ~frames:0)) (int 3) );
    ( "the window keeps max_history misses" >:: fun _ ->
      assert_that (RC.count (misses 5 ~frames:0)) (int 3) );
    ( "misses pushed out of the window no longer hold the aim" >:: fun _ ->
      let cal = misses 5 ~frames:0 in
      let cal = misses ~cal 3 ~frames:6 in
      assert_that (Rng_offset_scores.best (RC.scores cal)).frames (int (-6)) );
  ]

let () = run_test_tt_main ("rolling calibrator scores" >::: tests)

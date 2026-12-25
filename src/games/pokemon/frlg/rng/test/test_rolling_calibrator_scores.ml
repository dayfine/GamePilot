(* Rolling_calibrator's scores hold only the window's misses (max_history),
   so misses from an earlier session leave the grid as they leave the window;
   and console A's Pinsir misses (2026-12-24, 133-pinsir-rng testing-2), where
   the same Pinsir at the same aim three times has to move the aim. *)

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

(* The first run's five misses as the console's history kept them, newest first:
   implied boot and in-game offsets. *)
let pinsir_history =
  List.map
    (fun (boot, ingame) ->
      {
        RC.implied_boot_offset_ms = boot;
        implied_ingame_offset = ingame;
        candidates = [ (boot, ingame) ];
      })
    [
      (808.667, -121);
      (792.0, -118);
      (792.0, -117);
      (792.0, -116);
      (808.667, -125);
    ]

(* The second run's: seed rows and advances late, each aimed at 792 / -117. *)
let pinsir_misses =
  [ (-1, 12); (5, 4); (-1, 12); (-1, 10); (0, 5); (0, 5); (0, 5) ]

(* The aim after the run's misses, each timed with the recorded aim. *)
let pinsir_aim () =
  let boot = 792 and ingame = -117 in
  let start =
    RC.carry RC.empty ~origin_boot_offset_ms:boot ~origin_ingame_offset:ingame
      pinsir_history
  in
  let one (cal, aim) hit =
    match
      RC.record cal ~used_boot_offset_ms:boot ~used_ingame_offset:ingame
        ~used_csf_offset:(-0.5) ~hits:[ hit ]
    with
    | RC.Updated { state; estimate = e; _ } ->
        (state, (e.boot_offset_ms, e.ingame_offset))
    | Nothing_matched | Tied _ -> (cal, aim)
  in
  snd (List.fold_left one (start, (boot, ingame)) pinsir_misses)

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
    ( "the same lone state three times moves the aim onto it" >:: fun _ ->
      assert_that (pinsir_aim ()) (equal_to (792, -122)) );
  ]

let () = run_test_tt_main ("rolling calibrator scores" >::: tests)

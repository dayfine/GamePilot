(* A held hit resumed from saved histories: a wrong seed resets at once; when
   the catch fits the target seed too, the egg is read before the run trusts
   the hit, and the old hits dropped when the reading contradicts them.
   The fake console lands each egg where the reset's calibrations put it. *)

open OUnit2
open Matchers
open Frlg_actions
module P = Egg_held_phase
module H = Frlg_rng.Rng_calibration_history
module EH = Frlg_rng.Egg_calibration_histories

let target_seed = 0x2EC0
let row_late = 0x7899
let target_advance = 602

let target : P.target =
  {
    seed = target_seed;
    advance = target_advance;
    seed_values = [ 0xE665; target_seed; row_late ];
    seed_position = 1;
    model = Frlg_rng.Rng_timings.switch;
    egg_slot = 6;
    rare_candies = 0;
    commit = Save_and_check;
    iv_read = None;
  }

(* The saved hits of 2026-12-22: 602, 602 and 599 on one aim. *)
let aim : H.calibrations =
  { seed_offset = 1.; csf_offset = 0.1; ingame_offset = -2.3 }

let hit advance = (aim, { H.seed = target_seed; advance })
let saved_hits = [ hit 602; hit 602; hit 599 ]
let resumed_hist = { (EH.make aim) with held = { entries = saved_hits } }
let total (c : H.calibrations) = c.csf_offset +. c.ingame_offset

let pair ~seed held : Frlg_rng.Egg_miss_search.hit =
  let st advance = Frlg_rng.Rng_state.of_seed ~seed ~advance Any in
  let held = st held and pickup = st (held + 3000) in
  {
    held;
    pickup;
    egg = Frlg_rng.Egg_search.generate ~held ~pickup;
    held_delta = 0;
    pickup_delta = 0;
    shiny = Normal;
  }

type console = {
  hatches : int ref;
  aims : H.calibrations list ref;  (** Each reset's, newest first. *)
  steps : P.game_steps;
}

(* [lands]: the advance an egg at [aim] lands on; [also]: other advances every
   egg fits; [seeds]: each reset's seed (the last repeats). A search finds only
   what its window holds. *)
let console ?(also = []) ?(tied = []) ~lands seeds =
  let hatches = ref 0 and aims = ref [] in
  let seed () =
    List.nth seeds (min (List.length !aims) (List.length seeds) - 1)
  in
  let landed () =
    lands + Float.to_int (Float.round (total (List.hd !aims) -. total aim))
  in
  let egg_search ~(held : Frlg_rng.Egg_miss_search.window) ~pickup:_ _ =
    landed () :: also
    |> List.filter (fun a -> abs (a - held.target_advance) <= held.radius)
    |> List.map (pair ~seed:held.target_seed)
  in
  let steps : P.game_steps =
    {
      reset =
        (fun c ->
          aims := c :: !aims;
          Ok ());
      leave_house = (fun () -> true);
      egg_waiting = (fun () -> true);
      identify_seed =
        (fun () ->
          let seed = seed () in
          let hits =
            List.map (fun seed -> { H.seed; advance = 3000 }) (seed :: tied)
          in
          Ok (Egg_seed_id.Seed { seed; hits }));
      return_to_man = ignore;
      save = (fun () -> Ok ());
      take_egg = (fun () -> 60_000.);
      hatch =
        (fun ~on_steps:_ ->
          incr hatches;
          true);
      read_egg =
        (fun () ->
          P.Hatched { nature = None; gender = Unknown; level = 5; stats = None });
      candies =
        {
          use_rare_candy = (fun ~slot:_ -> false);
          read_miss = (fun ~slot:_ -> None);
        };
      egg_search;
      indistinguishable = (fun _ -> true);
      return_to_save = (fun () -> Ok ());
      show_counters = ignore;
      log = ignore;
    }
  in
  { hatches; aims; steps }

let run ?also ?(tied = [ target_seed ]) ?(hist = resumed_hist)
    ?(target = target) ~lands ~max_resets seeds =
  let c = console ?also ~tied ~lands seeds in
  match P.run ~hist c.steps target aim ~max_resets with
  | Ok (end_, state) -> (c, end_, state)
  | Error e -> assert_failure e

let advances (s : P.state) =
  List.map (fun (_, (h : H.state)) -> h.advance) s.hist.held.entries

let ints = equal_to ~printer:[%show: int list]
let int = equal_to ~printer:string_of_int
let bool = equal_to ~printer:string_of_bool

let committed_advance = function
  | P.Committed { frame; _ } -> Some frame.advance
  | _ -> None

(* Catches that fit no target seed: 12-22's 7899 or B574 for 2EC0. *)
let wrong_seed_tests =
  let wrong = run ~tied:[ 0xB574 ] ~lands:602 in
  [
    ( "a resumed hit: a wrong seed resets with no hatch" >:: fun _ ->
      let c, _, _ = wrong ~max_resets:3 [ row_late ] in
      assert_that !(c.hatches) (int 0) );
    ( "a resumed hit: a wrong seed keeps the saved hits" >:: fun _ ->
      let _, _, state = wrong ~max_resets:3 [ row_late ] in
      assert_that (advances state) (ints [ 602; 602; 599 ]) );
    ( "a resumed hit: always wrong seeds end at the resets' limit" >:: fun _ ->
      let _, end_, _ = wrong ~max_resets:7 [ row_late ] in
      assert_that (end_ = P.Out_of_resets) (bool true) );
    ( "a resumed hit: after wrong seeds the target's saves, no hatch"
    >:: fun _ ->
      let target = { target with commit = P.Save } in
      let c, end_, _ =
        run ~tied:[] ~target ~lands:601 ~max_resets:3 [ row_late; target_seed ]
      in
      assert_that
        (committed_advance end_, !(c.hatches))
        (equal_to (Some target_advance, 0)) );
    ( "no hit in any history: a wrong-seed egg is hatched" >:: fun _ ->
      let c, _, state =
        run ~tied:[ 0xB574 ] ~hist:(EH.make aim) ~lands:602 ~max_resets:1
          [ row_late ]
      in
      assert_that (!(c.hatches), advances state) (equal_to (1, [ 602 ])) );
    ( "a hit on another frame only: a wrong-seed egg is hatched" >:: fun _ ->
      let hist = { (EH.make aim) with held = { entries = [ hit 599 ] } } in
      let c, _, _ = run ~tied:[] ~hist ~lands:602 ~max_resets:1 [ row_late ] in
      assert_that !(c.hatches) (int 1) );
    ( "a hit this run confirmed: a wrong seed resets, tied or not" >:: fun _ ->
      let c, _, _ =
        run ~tied:[ 0xB574 ] ~hist:(EH.make aim) ~lands:602 ~max_resets:4
          [ target_seed; row_late ]
      in
      assert_that !(c.hatches) (int 1) );
  ]

(* The average of the saved hits is 601, so the first reset aims 1 later. *)
let stale_tests =
  [
    ( "a stale hit: the wrong-seed egg is hatched" >:: fun _ ->
      let c, _, _ = run ~lands:615 ~max_resets:1 [ row_late ] in
      assert_that !(c.hatches) (int 1) );
    ( "a stale hit: only the new reading is kept" >:: fun _ ->
      let _, _, state = run ~lands:615 ~max_resets:1 [ row_late ] in
      assert_that (advances state) (ints [ 616 ]) );
    ( "a stale hit: the held frame counts as not hit" >:: fun _ ->
      let _, _, state = run ~lands:615 ~max_resets:1 [ row_late ] in
      assert_that state.previously_hit_held_frame (bool false) );
    ( "a stale hit: the next reset aims by the whole miss" >:: fun _ ->
      let c, _, _ = run ~lands:615 ~max_resets:2 [ row_late ] in
      let moved = List.map total !(c.aims) in
      assert_that moved
        (elements_are
           [
             float_equal ~epsilon:0.6 (total aim -. 13.);
             float_equal ~epsilon:0.01 (total aim +. 1.);
           ]) );
    ( "a stale hit: the run goes on to commit on the target" >:: fun _ ->
      let _, end_, _ = run ~lands:615 ~max_resets:6 [ row_late; target_seed ] in
      assert_that (committed_advance end_) (is_some_and (int target_advance)) );
    ( "a stale hit: an egg that fits several other frames drops it too"
    >:: fun _ ->
      let _, _, state =
        run ~also:[ 640 ] ~lands:615 ~max_resets:1 [ row_late ]
      in
      assert_that (advances state) (ints []) );
  ]

let right_tests =
  [
    ( "a right hit: the saved hits are kept" >:: fun _ ->
      let _, _, state = run ~lands:602 ~max_resets:1 [ row_late ] in
      assert_that (advances state) (ints [ 602; 602; 599 ]) );
    ( "a right hit: still counts as hit" >:: fun _ ->
      let _, _, state = run ~lands:602 ~max_resets:1 [ row_late ] in
      assert_that state.previously_hit_held_frame (bool true) );
    ( "a right hit: one extra hatch, however many wrong seeds" >:: fun _ ->
      let c, _, _ = run ~lands:602 ~max_resets:4 [ row_late ] in
      assert_that !(c.hatches) (int 1) );
    ( "a right hit: the next target-seed egg commits" >:: fun _ ->
      let _, end_, _ = run ~lands:601 ~max_resets:2 [ row_late; target_seed ] in
      assert_that (committed_advance end_) (is_some_and (int target_advance)) );
    ( "a target-seed egg first commits with no extra hatch" >:: fun _ ->
      let c, _, _ = run ~lands:601 ~max_resets:1 [ target_seed ] in
      assert_that !(c.hatches) (int 1) );
    ( "4 frames from the saved hits is jitter" >:: fun _ ->
      let _, _, state = run ~lands:605 ~max_resets:1 [ row_late ] in
      assert_that state.previously_hit_held_frame (bool true) );
    ( "5 frames from the saved hits contradicts them" >:: fun _ ->
      let _, _, state = run ~lands:606 ~max_resets:1 [ row_late ] in
      assert_that (advances state) (ints [ 607 ]) );
    ( "an egg that also fits near the saved hits does not drop them" >:: fun _ ->
      let _, _, state =
        run ~also:[ 603 ] ~lands:615 ~max_resets:1 [ row_late ]
      in
      assert_that (advances state) (ints [ 602; 602; 599 ]) );
    ( "an egg that fits nothing is no reading: the next is hatched too"
    >:: fun _ ->
      let c, _, _ = run ~lands:900 ~max_resets:2 [ row_late ] in
      assert_that !(c.hatches) (int 2) );
  ]

(* 02 commits on a stale hit with no test egg, and 03's eggs find the save on
   599: what the next 02 starts from, the histories kept in a file. *)
module Hist = Egg_history_persistence
module Commit = Frlg_rng.Egg_held_commit
module Calibration = Frlg_rng.Switch_rng_calibration

let missed = { H.seed = target_seed; advance = target_advance }
let found = { missed with advance = 599 }
let console_id = "console-b"

let place ?(held = target_advance) ?(pickup = 2500) path =
  let saved_entry =
    match Calibration.load ~path () with
    | Ok store -> Calibration.find store ~console_id
    | Error _ -> None
  in
  let st advance = Frlg_rng.Rng_state.of_seed ~seed:target_seed ~advance Any in
  let egg : Frlg_rng.Egg_target.t =
    {
      held = st held;
      pickup = st pickup;
      pid = 0;
      shiny = Star;
      shiny_advances = [ pickup ];
    }
  in
  Some
    (Hist.make
       (Rng_miss_calibration.persistence ~path ?saved_entry ~console_id
          ~press_sequence:Wild ~now_s:0. ())
       ~compatibility:Low egg)

let save_only = { target with commit = P.Save }

(* 02 on the file's histories, the console as it was: 598 at [aim]. *)
let second_held path =
  let hist = Hist.load ~log:ignore (place path) Held ~initial:aim in
  run ~tied:[] ?hist ~target:save_only ~lands:598 ~max_resets:4 [ target_seed ]

(* The file after 02's first run, which landed on 599 and committed. *)
let after_first_held ctxt =
  let path =
    Filename.concat (bracket_tmpdir ctxt) "switch_rng_calibration.json"
  in
  let _, end_, state =
    run ~tied:[] ~target:save_only ~lands:598 ~max_resets:1 [ target_seed ]
  in
  assert_that (committed_advance end_) (is_some_and (int target_advance));
  Hist.save ~log:assert_failure (place path) Held state.hist;
  let commit : Commit.t =
    {
      species = "pichu";
      seed = target_seed;
      advance = target_advance;
      verified = false;
      aim = Pair;
    }
  in
  assert_bool "commit written"
    (Commit.record ~path:(Commit.path_beside (Some path)) ~console_id commit
    = Ok ());
  path

let corrected ?pickup ctxt =
  let path = after_first_held ctxt in
  Egg_held_handoff.correct ~log:ignore (place ?pickup path) ~missed ~found;
  path

let hatches_then_commits path =
  let c, end_, _ = second_held path in
  assert_that !(c.hatches) (gt (module Int_ord) 0);
  assert_that (committed_advance end_) (is_some_and (int target_advance))

(* Another held frame's hits are saved; [target]'s has none of its own. *)
let after_other_held ctxt =
  let path =
    Filename.concat (bracket_tmpdir ctxt) "switch_rng_calibration.json"
  in
  let hist = { (EH.make aim) with held = { entries = [ hit 1200 ] } } in
  Hist.save ~log:assert_failure (place ~held:1200 path) Held hist;
  Hist.load ~log:ignore (place path) Held ~initial:{ aim with csf_offset = 9. }

let carried_tests =
  [
    ( "a new held frame starts from carried offsets, with no hit" >:: fun ctxt ->
      assert_that (after_other_held ctxt)
        (is_some_and
           (all_of
              [
                field
                  (fun (h : EH.t) -> total h.calibrations)
                  (float_equal (total aim));
                field (fun (h : EH.t) -> List.length h.held.entries) (int 0);
              ])) );
    ( "with only carried offsets 02 hatches and does not commit" >:: fun ctxt ->
      let hist = after_other_held ctxt in
      let c, end_, _ =
        run ~tied:[] ?hist ~target:save_only ~lands:602 ~max_resets:1
          [ target_seed ]
      in
      assert_that !(c.hatches) (int 1);
      assert_that (committed_advance end_) is_none );
    ( "with only carried offsets a wrong seed is hatched too" >:: fun ctxt ->
      let hist = after_other_held ctxt in
      let c, _, _ =
        run ~tied:[] ?hist ~target:save_only ~lands:602 ~max_resets:1
          [ row_late ]
      in
      assert_that !(c.hatches) (int 1) );
  ]

type frame = H.state = { seed : int; advance : int } [@@deriving show]
type aim = Frlg_rng.Egg_target.aim = Single | Pair [@@deriving show]

type commit = Commit.t = {
  species : string;
  seed : int;
  advance : int;
  verified : bool;
  aim : aim;
}
[@@deriving test_matcher]

let wrong_save_tests =
  [
    ( "with nothing said of the save, 02 commits on the stale hit again"
    >:: fun ctxt ->
      let c, _, state = second_held (after_first_held ctxt) in
      assert_that (state.resets, !(c.hatches)) (equal_to (1, 0)) );
    ( "after the pickup's eggs named the frame, 02 hatches before it commits"
    >:: fun ctxt -> hatches_then_commits (corrected ctxt) );
    ( "corrected from a pickup on another target of that held frame"
    >:: fun ctxt -> hatches_then_commits (corrected ~pickup:2600 ctxt) );
    ( "the held history keeps the frame found alone" >:: fun ctxt ->
      let hist = Hist.load ~log:ignore (place (corrected ctxt)) Held in
      let held (h : EH.t) = List.map snd h.held.entries in
      assert_that
        (Option.map held (hist ~initial:aim))
        (is_some_and (equal_to ~printer:[%show: frame list] [ found ])) );
    ( "the commit names the frame found, not verified, for the same aim"
    >:: fun ctxt ->
      let path = Commit.path_beside (Some (corrected ctxt)) in
      assert_that
        (Commit.load ~path ~console_id)
        (is_ok_and_holds
           (is_some_and
              (match_commit
                 ~species:(equal_to ~printer:Fun.id "pichu")
                 ~seed:(int target_seed) ~advance:(int found.advance)
                 ~verified:(bool false)
                 ~aim:(equal_to ~printer:show_aim Pair)))) );
  ]

let () =
  run_test_tt_main
    ("egg_resumed_hit"
    >::: wrong_seed_tests @ stale_tests @ right_tests @ wrong_save_tests
         @ carried_tests)

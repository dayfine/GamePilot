(* Sv_dodging.Stretch_progress: how much of a stretch is behind when a batch
   starts, and how long the walk may still run past its end. *)
open OUnit2
open Matchers
open Sv_dodging.Stretch_progress

let move y hold_ms : Sv_rules.Walk_args.stick_move =
  { x = 0.; y; right_stick = (0., 0.); hold_ms; jump = false; dash = false }

(* Runs of 3 s, then a stand of 0.4 s. *)
let stretch =
  let parts, _ =
    Sv_dodging.Walk_stands.runs_then_stands [ move 1. 3_000; move 0. 400 ]
  in
  start parts ~ends_facing:30.

type progress = t = private {
  parts : Sv_dodging.Walk_stands.t;
  played_ms : int;
  tail : bool;
  tail_left : int;
  ends_facing : float;
}
[@@deriving test_matcher]

let number = equal_to ~printer:string_of_int
let truth = equal_to ~printer:string_of_bool

let is ?(parts = stretch.parts) ?(ends_facing = 30.) ~played_ms ~tail ~tail_left
    t =
  assert_that t
    (match_progress
       ~parts:
         (equal_to
            ~printer:(fun (p : Sv_dodging.Walk_stands.t) ->
              Printf.sprintf "runs of %d ms, standing: %b" p.runs_ms p.standing)
            parts)
       ~played_ms:(number played_ms) ~tail:(truth tail)
       ~tail_left:(number tail_left) ~ends_facing:(float_equal ends_facing))

let starts _ = is stretch ~played_ms:0 ~tail:false ~tail_left:4_000

let what_is_not_left_was_played _ =
  is
    (batch_begins stretch ~hold_ms:1_200)
    ~played_ms:1_800 ~tail:false ~tail_left:4_000

(* Two runs past the end share the 4 s; the runs are all behind by then. *)
let runs_past_the_end _ =
  let once = into_tail stretch ~ms:1_500 in
  is
    (batch_begins once ~hold_ms:1_500)
    ~played_ms:3_000 ~tail:true ~tail_left:2_500;
  is (into_tail once ~ms:1_000) ~played_ms:0 ~tail:true ~tail_left:1_500

let stands_at_the_end _ =
  let t = onto_stands (into_tail stretch ~ms:1_500) in
  assert_that t.parts.standing (truth true);
  assert_that t.parts.runs_ms (number 400);
  is
    (batch_begins t ~hold_ms:300)
    ~parts:(Sv_dodging.Walk_stands.standing_now stretch.parts)
    ~played_ms:100 ~tail:false ~tail_left:2_500

let a_new_line_keeps_the_rest _ =
  let t = batch_begins (into_tail stretch ~ms:1_500) ~hold_ms:1_500 in
  let on = along t ~ends_facing:(-10.) in
  is on ~ends_facing:(-10.) ~played_ms:3_000 ~tail:true ~tail_left:2_500

(* Twice as slow along the line at 60 degrees; not past its end. *)
let what_is_left_by_the_turn _ =
  let left ?(tail = false) deg ms = ms_left ~hold_ms:2_000 ~tail ~deg ~ms in
  assert_that (left 0. 500.) (number 1_500);
  assert_that (left 60. 1_001.) (number 1_500);
  assert_that (left ~tail:true 60. 1_001.) (number 999);
  assert_that (left 0. (-100.)) (number 2_000);
  assert_that (left 0. 2_100.) (number 0)

let () =
  run_test_tt_main
    ("stretch progress"
    >::: [
           "starts" >:: starts;
           "what is not left was played" >:: what_is_not_left_was_played;
           "runs past the end" >:: runs_past_the_end;
           "stands at the end" >:: stands_at_the_end;
           "what is left by the turn" >:: what_is_left_by_the_turn;
           "a new line keeps the rest" >:: a_new_line_keeps_the_rest;
         ])

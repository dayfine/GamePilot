(* Sv_walk.Next_way: when the way a source gives is taken. The source is made
   up: it answers by the picture's time. *)
open OUnit2
open Matchers
module Next = Sv_walk.Next_way
module Sent = Sv_walk.Sent_sticks
module Source = Sv_walk.Way_source

let ahead ?(camera = 0.) hold_ms : Sv_rules.Walk_args.stick_move =
  {
    x = 0.;
    y = 1.;
    right_stick = (camera, 0.);
    hold_ms;
    jump = false;
    dash = false;
  }

let sent moves =
  Sent.add Sent.none { asked_ms = 0.; from_ms = 0.; moves; turned = false }

let way ~asked_ms ~start_ms : Source.answer =
  Run { moves = [ ahead 4_000 ]; worked_out = { asked_ms; start_ms } }

(* Asked every 100 ms: the first time that answers anything but to run on. *)
let first_due ?(sent = sent [ ahead 9_000 ]) ?(from_ms = 0.) next =
  let rec at t_ms =
    if t_ms > 8_000. then None
    else
      match
        Next.ask next
          { t_ms; sent; battles = 0; in_battle = false; stands_since = None }
      with
      | Next.Run_on -> at (t_ms +. 100.)
      | due -> Some (t_ms, due)
  in
  at from_ms

let taken_at want =
  is_some_and
    (matching ~msg:"no way taken"
       (function t, Next.Take _ -> Some t | _ -> None)
       (float_equal want))

(* A source whose answer is given once, at this time. *)
let once at_ms answer (asked : Source.asked) : Source.answer =
  if asked.t_ms = at_ms then answer else Nothing_new

let taken_from_its_start_on _ =
  let next = Next.make (once 1_000. (way ~asked_ms:1_000. ~start_ms:1_350.)) in
  assert_that (first_due next) (taken_at 1_400.);
  assert_that (Next.news next) (size_is 1);
  assert_that (first_due ~from_ms:1_500. next) is_none

let a_slow_answer_is_taken_when_it_comes _ =
  let next = Next.make (once 1_500. (way ~asked_ms:1_000. ~start_ms:1_350.)) in
  assert_that (first_due next) (taken_at 1_500.)

let dropped source why =
  let next = Next.make source in
  assert_that (first_due next) is_none;
  assert_that (Next.news next) (elements_are [ equal_to (Next.Dropped why) ])

let too_late_or_too_old _ =
  dropped
    (once 2_000. (way ~asked_ms:1_000. ~start_ms:1_350.))
    (Next.Too_late 650.);
  dropped
    (once 5_000. (way ~asked_ms:1_000. ~start_ms:5_000.))
    (Next.Too_old 4_000.)

let from_before_a_battle _ =
  let next = Next.make (once 1_000. (way ~asked_ms:1_000. ~start_ms:1_100.)) in
  let sent = sent [ ahead 9_000 ] in
  assert_that
    (Next.battle_over next
       {
         t_ms = 1_050.;
         sent;
         battles = 1;
         in_battle = false;
         stands_since = None;
       })
    is_none;
  assert_that (first_due next) is_none

(* The player stands: its start is not waited for. *)
let a_way_at_once_after_a_battle _ =
  let next = Next.make (once 1_000. (way ~asked_ms:1_000. ~start_ms:1_350.)) in
  assert_that
    (Next.battle_over next
       {
         t_ms = 1_000.;
         sent = Sent.none;
         battles = 1;
         in_battle = false;
         stands_since = None;
       })
    (is_some_and (size_is 1))

(* The camera turns until 1.2 s, the way starts at 1.1. *)
let no_turn_of_the_camera_is_cut _ =
  let sent = sent [ ahead 1_000; ahead ~camera:0.5 200; ahead 9_000 ]
  and next = Next.make (once 1_000. (way ~asked_ms:900. ~start_ms:1_100.)) in
  assert_that (first_due ~sent next) (taken_at 1_200.)

(* The way it waited for still holds, and the reason is said once. *)
let not_known_runs_on _ =
  let source (asked : Source.asked) =
    if asked.t_ms = 0. then way ~asked_ms:0. ~start_ms:500.
    else Source.Unknown "no edge"
  in
  let next = Next.make source in
  assert_that (first_due next) (taken_at 500.);
  assert_that (first_due ~from_ms:600. next) is_none;
  assert_that (Next.news next)
    (elements_are
       (List.map equal_to
          [
            Next.Not_known "no edge";
            Taken
              { at_ms = 500.; worked_out = { asked_ms = 0.; start_ms = 500. } };
          ]))

let the_source_gives_up _ =
  let next = Next.make (once 700. (Give_up "no edge for 5 s")) in
  assert_that (first_due next)
    (is_some_and
       (matching ~msg:"not lost"
          (function _, Next.Lost why -> Some why | _ -> None)
          (equal_to "no edge for 5 s")))

let () =
  run_test_tt_main
    ("next way"
    >::: [
           "taken from its start on" >:: taken_from_its_start_on;
           "a slow answer is taken when it comes"
           >:: a_slow_answer_is_taken_when_it_comes;
           "too late or too old" >:: too_late_or_too_old;
           "from before a battle" >:: from_before_a_battle;
           "at once after a battle" >:: a_way_at_once_after_a_battle;
           "no turn of the camera is cut" >:: no_turn_of_the_camera_is_cut;
           "not known runs on" >:: not_known_runs_on;
           "the source gives up" >:: the_source_gives_up;
         ])

(* The screens after a ball on a fake clock: a catch only on the nickname
   question held 300 ms; the overworld without it is the foe fainting; a black
   screen that does not clear pauses. Each test checks one fact: the verdict,
   the B presses, or the looks' spacing. *)

open OUnit2
open Matchers
open Frlg_actions
module E = Battle_catch_end
module CR = Pokemon_catch.Catch_runner

(* The verdicts the step gives, from Catch_runner.event (whose other cases
   carry battle state no verdict here has). *)
type verdict =
  | Caught
  | Foe_fainted
  | Foe_ended
  | Unexpected of string
  | Other_event
[@@deriving show]

let verdict_of : CR.event -> verdict = function
  | Caught -> Caught
  | Foe_fainted -> Foe_fainted
  | Foe_ended -> Foe_ended
  | Unexpected why -> Unexpected why
  | _ -> Other_event

(* A B press takes this long on the fake clock, as a held button does. *)
let press_ms = 160.

type run = { verdict : verdict; presses : int; looks : float list }

(* [sight t] is what shows at [t] ms after the end began; the overworld
   shows from [overworld] ms on; an overworld check takes [check_ms]. *)
let run ?(balls_thrown = 1) ?(overworld = infinity) ?(check_ms = 0.) ?fled sight
    =
  let now = ref 0. and presses = ref 0 and looks = ref [] in
  let steps : E.game_steps =
    {
      look =
        (fun () ->
          looks := !now :: !looks;
          sight !now);
      now = (fun () -> !now);
      wait = (fun ms -> now := !now +. float_of_int ms);
      press_b =
        (fun () ->
          incr presses;
          now := !now +. press_ms);
      overworld_shows =
        (fun () ->
          now := !now +. check_ms;
          !now >= overworld);
    }
  in
  let event = E.finish ~log:ignore ?fled E.default_timing steps ~balls_thrown in
  { verdict = verdict_of event; presses = !presses; looks = List.rev !looks }

(* Console B, 2026-11-30 (articuno-testing-3): the question came up during
   the overworld check (START, 1.36 s), which began at the fourth look, 1500 ms;
   B right after it would have answered No. Here the question shows from
   1600 ms until a B. *)
let question_during_check () =
  let answered = ref false in
  let sight ms : E.sight =
    if !answered || ms < 1600. then Other else Nickname_question
  in
  let now = ref 0. and presses = ref 0 in
  let steps : E.game_steps =
    {
      look = (fun () -> sight !now);
      now = (fun () -> !now);
      wait = (fun ms -> now := !now +. float_of_int ms);
      press_b =
        (fun () ->
          incr presses;
          if !now >= 1600. then answered := true;
          now := !now +. press_ms);
      overworld_shows =
        (fun () ->
          now := !now +. 1360.;
          !answered);
    }
  in
  let event = E.finish ~log:ignore E.default_timing steps ~balls_thrown:1 in
  { verdict = verdict_of event; presses = !presses; looks = [] }

(* Messages, then the question from [t] ms on. *)
let question_at t ms : E.sight = if ms >= t then Nickname_question else Other

(* The question for 100 ms only, then messages and the overworld. *)
let flicker ms : E.sight =
  if ms >= 1000. && ms < 1100. then Nickname_question else Other

let is_verdict expected r =
  assert_that r.verdict (equal_to ~printer:show_verdict expected)

let presses expected r =
  assert_that r.presses (equal_to ~printer:string_of_int expected)

let verdict_tests =
  [
    ( "the question held: caught" >:: fun _ ->
      is_verdict Caught (run (question_at 0.)) );
    ( "messages, then the question held: caught" >:: fun _ ->
      is_verdict Caught (run (question_at 3000.)) );
    ( "the question with no ball thrown: unexpected" >:: fun _ ->
      is_verdict (Unexpected "nickname question before any ball was thrown")
        (run ~balls_thrown:0 (question_at 0.)) );
    ( "the overworld with no question: the foe fainted" >:: fun _ ->
      is_verdict Foe_fainted (run ~overworld:2000. (fun _ -> Other)) );
    ( "the Safari Zone's overworld with no question: the foe fled" >:: fun _ ->
      is_verdict Foe_ended (run ~fled:true ~overworld:2000. (fun _ -> Other)) );
    ( "a question under 300 ms is no catch" >:: fun _ ->
      is_verdict Foe_fainted (run ~overworld:4000. flicker) );
    ( "a black screen that never clears pauses" >:: fun _ ->
      is_verdict (Unexpected "the battle's black screen did not clear")
        (run (fun _ -> Black)) );
    ( "a black screen, then the question held: caught" >:: fun _ ->
      is_verdict Caught
        (run (fun ms -> if ms < 2000. then Black else Nickname_question)) );
    ( "the question up during the overworld check: caught, no B" >:: fun _ ->
      let r = question_during_check () in
      is_verdict Caught r;
      presses 0 r );
    ( "Use next or a move learn: stops, nothing pressed" >:: fun _ ->
      let r = run (fun ms -> if ms < 1000. then Other else Other_yes_no) in
      is_verdict
        (Unexpected
           "a YES/NO that is not the nickname question: nothing pressed") r;
      presses 0 r );
    ( "Use next up during the overworld check: no B (console B)" >:: fun _ ->
      let r =
        run ~check_ms:1360. (fun ms ->
            if ms < 1600. then Other else Other_yes_no)
      in
      is_verdict
        (Unexpected
           "a YES/NO that is not the nickname question: nothing pressed") r;
      presses 0 r );
    ( "nothing ends it: timed out" >:: fun _ ->
      is_verdict
        (Unexpected "timed out before the battle's end (no nickname question)")
        (run (fun _ -> Other)) );
  ]

let press_tests =
  [
    ( "no B while the question is read" >:: fun _ ->
      presses 0 (run (question_at 0.)) );
    ( "B through the messages before the question" >:: fun _ ->
      presses 1 (run (question_at 3000.)) );
    ("a black screen gets no B" >:: fun _ -> presses 0 (run (fun _ -> Black)));
  ]

let spacing_tests =
  [
    ( "looks 500 ms apart, a B press in between included" >:: fun _ ->
      assert_that
        (List.filteri (fun i _ -> i < 7) (run (fun _ -> Other)).looks)
        (elements_are
           (List.map float_equal
              [ 0.; 500.; 1000.; 1500.; 1500.; 2000.; 2500. ])) );
    ( "a fresh look after the overworld check, before B" >:: fun _ ->
      assert_that
        (List.filteri
           (fun i _ -> i < 6)
           (run ~check_ms:1360. (fun _ -> Other)).looks)
        (elements_are
           (List.map float_equal [ 0.; 500.; 1000.; 1500.; 2860.; 3020. ])) );
  ]

let () =
  run_test_tt_main
    ("battle_catch_end" >::: verdict_tests @ press_tests @ spacing_tests)

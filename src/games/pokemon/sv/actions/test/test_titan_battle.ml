(* Sv_actions.Titan_battle.run: the Titan check, then each phase, the talk
   between two phases of one battle cleared, the last phase to the event's
   end; the first error stops the battle.

   Fakes: [fake_game_steps] records each step's call in order, failing the
   step named by [fail_at]. *)

open OUnit2
open Matchers
module TB = Sv_actions.Titan_battle

let fake_game_steps ?(fail_at = "") () =
  let calls = ref [] in
  let step name =
    calls := name :: !calls;
    if name = fail_at then Error (name ^ " failed") else Ok ()
  in
  let steps : TB.game_steps =
    {
      confirm_titan = (fun () -> step "confirm");
      play_phase =
        (fun ~end_on_dialog ~double ->
          step
            ((if end_on_dialog then "phase to dialog" else "phase to overworld")
            ^ if double then " (double)" else ""));
      resume_after_talk = (fun () -> step "resume");
      log = ignore;
    }
  in
  (steps, calls)

let plays ?fail_at ?double_phases ~phases ~ends ~result expected _ =
  let steps, calls = fake_game_steps ?fail_at () in
  assert_that
    (TB.run ?double_phases steps ~phases ~ends)
    (equal_to ~printer:[%show: (unit, string) result] result);
  assert_that (List.rev !calls)
    (equal_to ~printer:[%show: string list] expected)

let () =
  run_test_tt_main
    ("Sv_actions.Titan_battle"
    >::: [
           "Bombirdier: two phases split by a talk, to the closing dialog"
           >:: plays ~phases:2 ~ends:Closing_dialog ~result:(Ok ())
                 [ "confirm"; "phase to dialog"; "resume"; "phase to dialog" ];
           "Klawf's first phase: one phase to the overworld"
           >:: plays ~phases:1 ~ends:Overworld ~result:(Ok ())
                 [ "confirm"; "phase to overworld" ];
           "a middle phase ends at the talk even when the battle ends in the \
            overworld"
           >:: plays ~phases:2 ~ends:Overworld ~result:(Ok ())
                 [
                   "confirm"; "phase to dialog"; "resume"; "phase to overworld";
                 ];
           "Bombirdier's second phase as a double battle"
           >:: plays ~double_phases:[ 2 ] ~phases:2 ~ends:Closing_dialog
                 ~result:(Ok ())
                 [
                   "confirm";
                   "phase to dialog";
                   "resume";
                   "phase to dialog (double)";
                 ];
           "no Titan: no phase played"
           >:: plays ~fail_at:"confirm" ~phases:2 ~ends:Closing_dialog
                 ~result:(Error "confirm failed") [ "confirm" ];
           "a talk not cleared stops the battle"
           >:: plays ~fail_at:"resume" ~phases:3 ~ends:Closing_dialog
                 ~result:(Error "resume failed")
                 [ "confirm"; "phase to dialog"; "resume" ];
           "no phases refused"
           >:: plays ~phases:0 ~ends:Closing_dialog
                 ~result:(Error "SV titan battle: phases must be at least 1.")
                 [];
         ])

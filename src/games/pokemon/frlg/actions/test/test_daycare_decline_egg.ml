(* Daycare_decline_egg over fake_game_steps: the egg declined when the man
   talks, nothing answered when no talk starts. *)

open OUnit2
open Matchers
open Frlg_actions

let strings = equal_to ~printer:(String.concat "; ")

let fake_game_steps ~talks calls : Daycare_decline_egg.game_steps =
  let call s = calls := s :: !calls in
  {
    talk_to_man =
      (fun () ->
        call "talk";
        talks);
    decline_egg = (fun () -> call "decline");
  }

let run ~talks =
  let calls = ref [] in
  let outcome = Daycare_decline_egg.decline (fake_game_steps ~talks calls) in
  (Daycare_decline_egg.describe outcome, List.rev !calls)

let test_declines_when_he_talks _ =
  let line, calls = run ~talks:true in
  assert_that calls (strings [ "talk"; "decline" ]);
  assert_that line (equal_to "Day Care: the man's egg declined.")

let test_nothing_answered_without_talk _ =
  let line, calls = run ~talks:false in
  assert_that calls (strings [ "talk" ]);
  assert_that line
    (equal_to "Day Care: no egg waiting (no talk below his egg spot).")

let suite =
  "daycare_decline_egg"
  >::: [
         "declines when he talks" >:: test_declines_when_he_talks;
         "nothing answered without a talk"
         >:: test_nothing_answered_without_talk;
       ]

let () = run_test_tt_main suite

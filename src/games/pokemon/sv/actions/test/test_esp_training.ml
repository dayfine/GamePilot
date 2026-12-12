(* Sv_actions.Esp_training: each emotion answered with its button, a grey round
   change with B, a press that does not show pressed repeated, the end when no
   bubble shows, and the last round when no emotion shows; the fork's waits.

   Fakes: [fake_game_steps] plays a script of rounds: each a [Some emotion] (or
   [None]: no emotion read) and whether its answer shows pressed; the bubble
   shows while rounds are left. It records each wait with its timeout ("bubble
   15000") and each press ("press X"). *)

open OUnit2
open Matchers
module ET = Sv_actions.Esp_training
module Screen = Sv_readers.Esp_training_screen

type round = { emotion : Screen.emotion option; shows_pressed : bool }

let round ?(shows_pressed = true) emotion = { emotion; shows_pressed }

let button_name : Wire.button -> string = function
  | A -> "A"
  | B -> "B"
  | X -> "X"
  | Y -> "Y"
  | _ -> "other"

let fake_game_steps rounds =
  let left = ref rounds in
  let did = ref [] in
  let record s = did := s :: !did in
  let current () = match !left with r :: _ -> Some r | [] -> None in
  let steps : ET.game_steps =
    {
      await_bubble =
        (fun ~timeout_ms ->
          record (Printf.sprintf "bubble %d" timeout_ms);
          Option.is_some (current ()));
      await_emotion =
        (fun ~timeout_ms ->
          record (Printf.sprintf "emotion %d" timeout_ms);
          Option.bind (current ()) (fun r -> r.emotion));
      await_answer_pressed =
        (fun ~timeout_ms ->
          record (Printf.sprintf "pressed %d" timeout_ms);
          Option.fold ~none:false ~some:(fun r -> r.shows_pressed) (current ()));
      await_bubble_gone =
        (fun ~timeout_ms ->
          record (Printf.sprintf "gone %d" timeout_ms);
          (left := match !left with _ :: rest -> rest | [] -> []);
          true);
      press = (fun b -> record ("press " ^ button_name b));
      log = ignore;
    }
  in
  (steps, fun () -> List.rev !did)

let run rounds =
  let steps, did = fake_game_steps rounds in
  let tally = ET.run steps in
  (tally, did ())

let strings = equal_to ~printer:(String.concat "; ")
let presses did = List.filter (String.starts_with ~prefix:"press ") did

let test_answers_each_emotion _ =
  let _, did =
    run
      [
        round (Some Red);
        round (Some Yellow);
        round (Some Blue);
        round (Some Green);
        round (Some Grey);
      ]
  in
  assert_that (presses did)
    (strings [ "press X"; "press A"; "press B"; "press Y"; "press B" ])

let test_one_round_waits_as_the_fork _ =
  let _, did = run [ round (Some Red) ] in
  assert_that did
    (strings
       [
         "bubble 15000";
         "emotion 5000";
         "press X";
         "pressed 1000";
         "gone 15000";
         "bubble 15000";
       ])

let test_repeats_a_press_not_shown _ =
  let _, did = run [ round ~shows_pressed:false (Some Green) ] in
  assert_that (presses did) (strings [ "press Y"; "press Y" ])

let test_tallies_answers_and_round_changes _ =
  let tally, _ =
    run [ round (Some Red); round (Some Grey); round (Some Blue) ]
  in
  assert_that tally (equal_to ET.{ answered = 2; round_changes = 1 })

let test_no_emotion_ends_after_its_press _ =
  let tally, did = run [ round None; round (Some Red) ] in
  assert_that (presses did) (strings [ "press X" ]);
  assert_that (List.rev did |> List.hd) (equal_to "gone 15000");
  assert_that tally (equal_to ET.{ answered = 0; round_changes = 0 })

let test_no_bubble_ends_at_once _ =
  let tally, did = run [] in
  assert_that did (strings [ "bubble 15000" ]);
  assert_that tally (equal_to ET.{ answered = 0; round_changes = 0 })

let () =
  run_test_tt_main
    ("Esp_training"
    >::: [
           "answers each emotion" >:: test_answers_each_emotion;
           "one round waits as the fork" >:: test_one_round_waits_as_the_fork;
           "repeats a press not shown" >:: test_repeats_a_press_not_shown;
           "tallies answers and round changes"
           >:: test_tallies_answers_and_round_changes;
           "no emotion ends after its press"
           >:: test_no_emotion_ends_after_its_press;
           "no bubble ends at once" >:: test_no_bubble_ends_at_once;
         ])

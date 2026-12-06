(* Unit tests for Swsh_autostory.Talk_facing: a tap toward each heading, then A,
   until a dialog opens. *)

open OUnit2
open Matchers
module Talk = Swsh_autostory.Talk_facing

let no_text = Engine_run.Failure.cause "talk_no_text" "A did not open a dialog"

let fake ~answers_at =
  let faced = ref [] in
  let steps : Talk.game_steps =
    {
      face = (fun h -> faced := h :: !faced);
      talk =
        (fun () ->
          match !faced with
          | h :: _ when h = answers_at -> Ok ()
          | [] when Float.is_nan answers_at -> Ok ()
          | _ -> Error no_text);
      log = ignore;
    }
  in
  (steps, faced)

let test_no_faces_talks_at_once _ =
  let steps, faced = fake ~answers_at:Float.nan in
  assert_that (Talk.run steps ~faces:[]) is_ok;
  assert_that !faced (equal_to [])

let test_tries_until_one_answers _ =
  let steps, faced = fake ~answers_at:180. in
  assert_that (Talk.run steps ~faces:[ 270.; 180.; 0. ]) is_ok;
  assert_that (List.rev !faced) (equal_to [ 270.; 180. ])

let test_nobody _ =
  let steps, _ = fake ~answers_at:90. in
  match Talk.run steps ~faces:[ 270.; 180. ] with
  | Error c -> assert_that c.code (equal_to ~printer:Fun.id "talk_no_text")
  | Ok () -> assert_failure "expected talk_no_text"

let test_other_failure_stops _ =
  let faced = ref 0 in
  let steps : Talk.game_steps =
    {
      face = (fun _ -> incr faced);
      talk = (fun () -> Error (Engine_run.Failure.cause "battle_lost" "lost"));
      log = ignore;
    }
  in
  (match Talk.run steps ~faces:[ 270.; 180. ] with
  | Error c -> assert_that c.code (equal_to ~printer:Fun.id "battle_lost")
  | Ok () -> assert_failure "expected battle_lost");
  assert_that !faced (equal_to 1)

let test_args _ =
  assert_that
    (Talk.faces_of_args [ ("face", `List [ `Int 270; `Float 180. ]) ])
    (is_ok_and_holds (equal_to [ 270.; 180. ]));
  assert_that (Talk.faces_of_args []) (is_ok_and_holds (equal_to []))

let () =
  run_test_tt_main
    ("talk_facing"
    >::: [
           "no faces talks at once" >:: test_no_faces_talks_at_once;
           "tries until one answers" >:: test_tries_until_one_answers;
           "nobody" >:: test_nobody;
           "other failure stops" >:: test_other_failure_stops;
           "args" >:: test_args;
         ])

(* Unit tests for Swsh_autostory.Talk_facing: a tap toward each heading, then A,
   until a dialog opens. *)

open OUnit2
open Matchers
module Talk = Swsh_autostory.Talk_facing
module Failure = Engine_run.Failure

let no_text =
  Failure.cause Swsh_autostory.Mash_control.no_text_code
    "A did not open a dialog"

let headings =
  equal_to ~printer:(fun l -> String.concat "; " (List.map string_of_float l))

let fails_with code =
  is_error_and_holds
    (field (fun (c : Failure.cause) -> c.code) (equal_to ~printer:Fun.id code))

(* Stands in for the game: someone stands only on the [answers_at] side, so A
   opens a dialog only after the player last faced that heading (or, with nan,
   without facing at all). The headings faced are recorded, newest first. *)
let fake ~answers_at =
  let faced = ref [] in
  let steps : Talk.game_steps =
    {
      face =
        (fun h ->
          faced := h :: !faced;
          Ok ());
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
  assert_that !faced (headings [])

let test_tries_until_one_answers _ =
  let steps, faced = fake ~answers_at:180. in
  assert_that (Talk.run steps ~faces:[ 270.; 180.; 0. ]) is_ok;
  assert_that (List.rev !faced) (headings [ 270.; 180. ])

let test_nobody _ =
  let steps, _ = fake ~answers_at:90. in
  assert_that
    (Talk.run steps ~faces:[ 270.; 180. ])
    (fails_with Swsh_autostory.Mash_control.no_text_code)

let test_other_failure_stops _ =
  let faced = ref 0 in
  let steps : Talk.game_steps =
    {
      face =
        (fun _ ->
          incr faced;
          Ok ());
      talk = (fun () -> Error (Failure.cause "battle_lost" "lost"));
      log = ignore;
    }
  in
  assert_that (Talk.run steps ~faces:[ 270.; 180. ]) (fails_with "battle_lost");
  assert_that !faced (equal_to ~printer:string_of_int 1)

let test_face_failure_stops _ =
  let talked = ref false in
  let steps : Talk.game_steps =
    {
      face = (fun _ -> Error (Failure.cause "face" "no such heading"));
      talk =
        (fun () ->
          talked := true;
          Ok ());
      log = ignore;
    }
  in
  assert_that (Talk.run steps ~faces:[ 270. ]) (fails_with "face");
  assert_that !talked (equal_to ~printer:string_of_bool false)

let test_args _ =
  assert_that
    (Talk.faces_of_args [ ("face", `List [ `Int 270; `Float 180. ]) ])
    (is_ok_and_holds (headings [ 270.; 180. ]));
  assert_that (Talk.faces_of_args []) (is_ok_and_holds (headings []))

let () =
  run_test_tt_main
    ("talk_facing"
    >::: [
           "no faces talks at once" >:: test_no_faces_talks_at_once;
           "tries until one answers" >:: test_tries_until_one_answers;
           "nobody" >:: test_nobody;
           "other failure stops" >:: test_other_failure_stops;
           "face failure stops" >:: test_face_failure_stops;
           "args" >:: test_args;
         ])

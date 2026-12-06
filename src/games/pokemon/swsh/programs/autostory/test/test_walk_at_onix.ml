(* Unit tests for Swsh_autostory.Walk_at_onix: looking for the target, turning
   the camera toward it, walking when it is centred, and stopping on the
   battle. *)

open OUnit2
open Matchers
module Onix = Swsh_autostory.Walk_at_onix

type call = Turn of float * int | Walk

(* [seen] is what each find returns in turn; [left] is when a walk leaves the
   overworld (its 1-based index among walks). *)
let walk_at ?(battle_after_finds = max_int) ?left ~seen () =
  let seen = ref seen and calls = ref [] and walks = ref 0 and finds = ref 0 in
  let steps : Onix.game_steps =
    {
      find =
        (fun () ->
          incr finds;
          match !seen with
          | x :: rest ->
              seen := rest;
              x
          | [] -> None);
      turn_camera =
        (fun ~x ~hold_ms ->
          calls := Turn (x, hold_ms) :: !calls;
          Ok ());
      walk_ahead =
        (fun _ ->
          incr walks;
          calls := Walk :: !calls;
          Ok (Some !walks = left));
      battle_started = (fun () -> !finds >= battle_after_finds);
      log = ignore;
    }
  in
  let result = Onix.run steps in
  (result, List.rev !calls)

let code = function
  | Ok () -> "ok"
  | Error (c : Engine_run.Failure.cause) -> c.code

let test_turns_then_walks _ =
  (* Off to the right at 0.80: one tap right; then centred: walk, and that walk
     meets the battle's flash. *)
  let result, calls = walk_at ~left:1 ~seen:[ Some 0.80; Some 0.52 ] () in
  assert_that (code result) (equal_to ~printer:Fun.id "ok");
  assert_that calls (equal_to [ Turn (1., 400); Walk ])

let test_looks_right_when_unseen _ =
  let result, calls = walk_at ~left:1 ~seen:[ None; Some 0.45 ] () in
  assert_that (code result) (equal_to ~printer:Fun.id "ok");
  assert_that calls (equal_to [ Turn (1., 300); Walk ])

let test_turns_left _ =
  let result, calls = walk_at ~left:1 ~seen:[ Some 0.3; Some 0.5 ] () in
  assert_that (code result) (equal_to ~printer:Fun.id "ok");
  assert_that calls (equal_to [ Turn (-1., 300); Walk ])

let test_battle_on_screen _ =
  let result, calls = walk_at ~battle_after_finds:0 ~seen:[] () in
  assert_that (code result) (equal_to ~printer:Fun.id "ok");
  assert_that calls (equal_to [])

let test_not_seen _ =
  let result, _ = walk_at ~seen:[] () in
  assert_that (code result) (equal_to ~printer:Fun.id "target_not_seen")

let test_not_reached _ =
  let result, _ = walk_at ~seen:(List.init 50 (fun _ -> Some 0.5)) () in
  assert_that (code result) (equal_to ~printer:Fun.id "target_not_reached")

let test_tap_ms _ =
  assert_that (Onix.camera_tap_ms ~off_center:0.01) (equal_to 60);
  assert_that (Onix.camera_tap_ms ~off_center:(-0.2)) (equal_to 300);
  assert_that (Onix.camera_tap_ms ~off_center:0.45) (equal_to 400)

let () =
  run_test_tt_main
    ("walk_at_onix"
    >::: [
           "turns then walks" >:: test_turns_then_walks;
           "looks right when unseen" >:: test_looks_right_when_unseen;
           "turns left" >:: test_turns_left;
           "battle on screen" >:: test_battle_on_screen;
           "not seen" >:: test_not_seen;
           "not reached" >:: test_not_reached;
           "tap ms" >:: test_tap_ms;
         ])

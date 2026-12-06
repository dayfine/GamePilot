(* Unit tests for Swsh_autostory.Uniform_number: A until the keypad's OK is
   lit, then +. *)

open OUnit2
open Matchers
module Uniform = Swsh_autostory.Uniform_number

let fake ~lit_after =
  let pressed = ref [] in
  let clock = ref 0. in
  let steps : Uniform.game_steps =
    {
      ok_lit = (fun () -> List.length !pressed >= lit_after);
      submit =
        (fun cmds ->
          List.iter
            (function
              | Wire.Press { buttons; _ } -> pressed := buttons @ !pressed
              | _ -> ())
            cmds;
          clock := !clock +. 600.);
      now = (fun () -> !clock);
      log = ignore;
    }
  in
  (steps, pressed)

let test_a_until_lit_then_plus _ =
  let steps, pressed = fake ~lit_after:3 in
  assert_that (Uniform.run steps ~timeout_ms:60_000) is_ok;
  assert_that (List.rev !pressed) (equal_to Wire.[ A; A; A; Plus ])

let test_never_lit _ =
  let steps, _ = fake ~lit_after:max_int in
  match Uniform.run steps ~timeout_ms:3_000 with
  | Error c -> assert_that c.code (equal_to ~printer:Fun.id "keypad_not_seen")
  | Ok () -> assert_failure "expected keypad_not_seen"

let () =
  run_test_tt_main
    ("uniform_number"
    >::: [
           "A until lit, then +" >:: test_a_until_lit_then_plus;
           "never lit" >:: test_never_lit;
         ])

(* Foe_moves.once_per_foe: a walk battle reads the foe's name once per
   foe, not once per turn. *)
open OUnit2
open Matchers
open Frlg_actions

let counted answers =
  let calls = ref 0 in
  let q = Queue.of_seq (List.to_seq answers) in
  let choose () =
    incr calls;
    Option.join (Queue.take_opt q)
  in
  (choose, calls)

let ints = [%show: int list option]

let test_reads_once_until_forgotten _ =
  let choose, calls = counted [ Some [ 3; 0 ]; Some [ 0 ] ] in
  let read, forget = Foe_moves.once_per_foe choose in
  let first = read () in
  let second = read () in
  forget ();
  let third = read () in
  assert_that first (equal_to ~printer:ints (Some [ 3; 0 ]));
  assert_that second (equal_to ~printer:ints (Some [ 3; 0 ]));
  assert_that third (equal_to ~printer:ints (Some [ 0 ]));
  assert_that !calls (equal_to ~msg:"reads" 2)

let test_unread_name_tried_again _ =
  let choose, calls = counted [ None; Some [ 3 ] ] in
  let read, _ = Foe_moves.once_per_foe choose in
  let first = read () in
  let second = read () in
  assert_that first (equal_to ~printer:ints None);
  assert_that second (equal_to ~printer:ints (Some [ 3 ]));
  assert_that !calls (equal_to ~msg:"reads" 2)

let () =
  run_test_tt_main
    ("once_per_foe"
    >::: [
           "reads_once_until_forgotten" >:: test_reads_once_until_forgotten;
           "unread_name_tried_again" >:: test_unread_name_tried_again;
         ])

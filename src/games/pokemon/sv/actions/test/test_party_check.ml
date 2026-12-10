(* Sv_actions.Party_check.run over fake game steps: a party whose members' moves
   pages show fixed type icon colours. Checks a party as expected, a wrong move
   order, a move too many, a slot that does not open, and that every slot named
   is read even after one differs. *)

open OUnit2
open Matchers
module PC = Sv_actions.Party_check
module T = Sv_rules.Move_type

let rgb r g b : Wire.rgb = { r; g; b }
let normal = Some (rgb 160. 160. 160.)
let fire = Some (rgb 228. 40. 40.)
let dark = Some (rgb 76. 64. 60.)
let flying = Some (rgb 128. 184. 240.)

(* The saves' party: Skeledirge (Torch Song, Flamethrower, Tackle, Snarl), then
   Fletchinder with two moves. *)
let skeledirge = [ fire; fire; normal; dark ]
let fletchinder = [ normal; flying; None; None ]

let expected : Sv_rules.Action.party_slot list =
  [
    { slot = 1; moves = [ T.Fire; T.Fire; T.Normal; T.Dark ] };
    { slot = 2; moves = [ T.Normal; T.Flying ] };
  ]

(* Fake steps over [party]; the members read, in order. *)
let fake party =
  let party = Array.of_list party and reads = ref [] in
  let read_moves ~member =
    reads := member :: !reads;
    if member <= Array.length party then Ok party.(member - 1)
    else Error "the summary's moves page did not open."
  in
  ({ PC.read_moves; log = ignore }, fun () -> List.rev !reads)

let test_party_as_expected _ =
  let steps, reads = fake [ skeledirge; fletchinder ] in
  assert_that (PC.run steps ~slots:expected) (equal_to (Ok ()));
  assert_that (reads ()) (equal_to [ 1; 2 ])

let test_wrong_order_names_slot_and_reads _ =
  let steps, reads = fake [ fletchinder; skeledirge ] in
  assert_that
    (PC.run steps ~slots:expected)
    (equal_to
       ~printer:(function Ok () -> "ok" | Error e -> e)
       (Error
          "SV party_check: slot 1 expected fire, fire, normal, dark but read \
           normal/rock, flying, empty, empty; slot 2 expected normal, flying \
           but read fire, fire, normal/rock, dark."));
  assert_that (reads ()) (equal_to [ 1; 2 ])

let test_a_move_too_many_fails _ =
  let steps, _ = fake [ skeledirge; [ normal; flying; fire; None ] ] in
  assert_that
    (PC.run steps ~slots:expected)
    (equal_to
       ~printer:(function Ok () -> "ok" | Error e -> e)
       (Error
          "SV party_check: slot 2 expected normal, flying but read \
           normal/rock, flying, fire, empty."))

let test_a_page_that_does_not_open_fails _ =
  let steps, _ = fake [ skeledirge ] in
  assert_that
    (PC.run steps ~slots:expected)
    (equal_to
       ~printer:(function Ok () -> "ok" | Error e -> e)
       (Error "SV party_check: slot 2: the summary's moves page did not open."))

let () =
  run_test_tt_main
    ("Sv_actions.Party_check"
    >::: [
           "a party as expected passes" >:: test_party_as_expected;
           "a wrong order fails naming each slot, expected and read"
           >:: test_wrong_order_names_slot_and_reads;
           "a move below the expected ones fails" >:: test_a_move_too_many_fails;
           "a moves page that does not open fails"
           >:: test_a_page_that_does_not_open_fails;
         ])

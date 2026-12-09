(* Sv_actions.Party_lead.run over fake game steps: a party whose members' moves
   pages show fixed type icon colours, and a swap that trades two members.
   Checks the member found by its moves, the swap asked for, the check after,
   and the failures. *)

open OUnit2
open Matchers
module PL = Sv_actions.Party_lead
module T = Sv_rules.Move_type

let rgb r g b : Wire.rgb = { r; g; b }
let normal = Some (rgb 160. 160. 160.)
let fire = Some (rgb 228. 40. 40.)
let dark = Some (rgb 76. 64. 60.)
let flying = Some (rgb 128. 184. 240.)
let fairy = Some (rgb 240. 112. 240.)
let psychic = Some (rgb 240. 64. 120.)

(* The save's party: Fletchinder, Skeledirge, Kirlia. *)
let fletchinder = [ normal; flying; normal; fire ]
let skeledirge = [ fire; normal; normal; dark ]
let kirlia = [ normal; fairy; normal; psychic ]
let skeledirge_moves = [ T.Fire; T.Normal; T.Normal; T.Dark ]

(* Fake steps over [party]; [swap_works] false leaves the party as it was. The
   members swapped with the lead, in order, and the members read. *)
let fake ?(swap_works = true) party =
  let party = ref (Array.of_list party) in
  let swaps = ref [] and reads = ref [] in
  let read_moves ~member =
    reads := member :: !reads;
    if member <= Array.length !party then Ok !party.(member - 1)
    else Error "the summary's moves page did not open."
  in
  let swap_with_lead ~member =
    swaps := member :: !swaps;
    if swap_works then (
      let p = Array.copy !party in
      p.(0) <- !party.(member - 1);
      p.(member - 1) <- !party.(0);
      party := p);
    Ok ()
  in
  ( { PL.read_moves; swap_with_lead; log = ignore },
    (fun () -> List.rev !swaps),
    fun () -> List.rev !reads )

let test_swaps_the_member_to_the_lead _ =
  let steps, swaps, reads = fake [ fletchinder; skeledirge; kirlia ] in
  assert_that (PL.run steps ~moves:skeledirge_moves) (equal_to (Ok ()));
  assert_that (swaps ()) (equal_to [ 2 ]);
  assert_that (reads ()) (equal_to [ 1; 2; 1 ])

let test_lead_already_there _ =
  let steps, swaps, _ = fake [ skeledirge; fletchinder; kirlia ] in
  assert_that (PL.run steps ~moves:skeledirge_moves) (equal_to (Ok ()));
  assert_that (swaps ()) (equal_to [])

let test_only_the_moves_named_are_read _ =
  let steps, swaps, _ = fake [ fletchinder; kirlia ] in
  assert_that (PL.run steps ~moves:[ T.Normal; T.Fairy ]) (equal_to (Ok ()));
  assert_that (swaps ()) (equal_to [ 2 ])

let is_error = function Error _ -> true | Ok () -> false

let test_no_member_shows_the_moves _ =
  let steps, swaps, _ = fake [ fletchinder; kirlia ] in
  assert_that
    (is_error (PL.run steps ~moves:skeledirge_moves))
    (equal_to ~printer:string_of_bool true);
  assert_that (swaps ()) (equal_to [])

let test_a_swap_that_did_not_take_fails _ =
  let steps, _, _ = fake ~swap_works:false [ fletchinder; skeledirge ] in
  assert_that
    (PL.run steps ~moves:skeledirge_moves)
    (equal_to
       (Error
          "SV lead_with: after the swap the lead's moves do not show fire, \
           normal, normal, dark."))

let () =
  run_test_tt_main
    ("Sv_actions.Party_lead"
    >::: [
           "the member with the moves is swapped to the lead"
           >:: test_swaps_the_member_to_the_lead;
           "a lead that already shows them: no swap" >:: test_lead_already_there;
           "only the moves named are checked"
           >:: test_only_the_moves_named_are_read;
           "no member shows the moves: fails, no swap"
           >:: test_no_member_shows_the_moves;
           "a swap that did not take fails on the lead's moves"
           >:: test_a_swap_that_did_not_take_fails;
         ])

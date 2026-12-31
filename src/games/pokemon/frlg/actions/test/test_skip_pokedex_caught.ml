(* skip_if pokedex_caught:<species>: holds only on a caught entry (the Poké
   Ball on its row), so a species seen in a trainer's party does not skip a
   step that is there to own it (dex_evolutions 07, console B 2026-11-30:
   Cloyster seen, not caught). *)

open OUnit2
open Matchers
open Frlg_actions

let holds entry = snd (Skip_conditions.answer ~want:Caught (Ok entry))

let all_hold species =
  let entry s = Ok Pokedex_entry.(if s = "seen" then Seen else Caught) in
  snd (Skip_conditions.answer_all ~want:Caught ~entry species)

let species = [ ("cloyster", "CLOYSTER") ]

let tests =
  [
    ( "caught: holds" >:: fun _ ->
      assert_that (holds Pokedex_entry.Caught) (equal_to true) );
    ( "seen, not caught: does not hold" >:: fun _ ->
      assert_that (holds Pokedex_entry.Seen) (equal_to false) );
    ( "not seen: does not hold" >:: fun _ ->
      assert_that (holds Pokedex_entry.Not_seen) (equal_to false) );
    ( "a Kanto species checks" >:: fun _ ->
      assert_that
        (Skip_conditions.check species "pokedex_caught:cloyster")
        is_ok );
    ( "a species outside Kanto's dex is refused" >:: fun _ ->
      assert_that (Skip_conditions.check species "pokedex_caught:mew") is_error
    );
    ( "several species: holds when all are caught" >:: fun _ ->
      assert_that (all_hold [ "a"; "b" ]) (equal_to true) );
    ( "several species: does not hold when the last is only seen" >:: fun _ ->
      assert_that (all_hold [ "a"; "seen" ]) (equal_to false) );
    ( "several species: does not hold when the first is only seen" >:: fun _ ->
      assert_that (all_hold [ "seen"; "a" ]) (equal_to false) );
    ( "several species: an unknown one is refused" >:: fun _ ->
      assert_that
        (Skip_conditions.check species "pokedex_caught:cloyster,mew")
        is_error );
    ( "reads the Pokédex" >:: fun _ ->
      assert_that
        (Skip_conditions.reads_pokedex "pokedex_caught:cloyster")
        (equal_to true) );
  ]

let () = run_test_tt_main ("skip pokedex_caught" >::: tests)

(* Census_ledger: a census's Pokémon counted toward the ledger's lines (an
   evolution toward the line listing it, unless it has a line of its own),
   and the census file's round trip. *)

open OUnit2
open Matchers
open Frlg_actions
module L = Census_ledger

let lines : L.line list =
  [
    { species = "horsea"; wanted = 2; also = [ "seadra" ] };
    { species = "magnemite"; wanted = 1; also = [] };
    { species = "magneton"; wanted = 1; also = [] };
  ]

let mon ?shiny box slot species : Box_census_steps.entry =
  {
    box;
    walked = box;
    slot;
    position = Pc_box_walk.slot_position slot;
    species = Some species;
    level = None;
    shiny;
  }

let census =
  [
    mon ~shiny:true 0 0 "horsea";
    mon ~shiny:true 0 1 "seadra";
    mon ~shiny:false 0 2 "magneton";
    mon 1 0 "lapras";
    mon ~shiny:true 1 1 "eevee";
  ]

let haves =
  List.map
    (fun (h : L.have) -> (h.species, h.shiny, h.total))
    (L.tally lines census)

(* Voltorb wants one; the two Electrode are statics of their own (the
   ledger lists no "also" for Voltorb). *)
let voltorb_line : L.line list =
  [ { species = "voltorb"; wanted = 1; also = [] } ]

let voltorb_still_needed =
  List.map
    (fun (h : L.have) -> h.wanted - h.shiny)
    (L.tally voltorb_line
       [
         mon ~shiny:true 0 0 "electrode";
         mon ~shiny:true 0 1 "electrode";
         mon ~shiny:false 0 2 "voltorb";
       ])

let cases =
  [
    ( "a slot whose species did not read: one unread, counted for no line"
    >:: fun _ ->
      let glitch : Box_census_steps.entry =
        {
          box = 4;
          walked = 4;
          slot = 0;
          position = 0;
          species = None;
          level = None;
          shiny = None;
        }
      in
      let entries = [ glitch; mon ~shiny:true 0 0 "voltorb" ] in
      assert_that
        (L.unread entries, L.shiny_counts voltorb_line entries)
        (equal_to (1, [ ("voltorb", 1) ])) );
    ( "Electrode is no Voltorb: 1 Voltorb missing, 2 Electrode, still needed"
    >:: fun _ -> assert_that voltorb_still_needed (equal_to [ 1 ]) );
    ( "an evolution counts toward the line listing it" >:: fun _ ->
      assert_that (List.hd haves) (equal_to ("horsea", 2, 2)) );
    ( "an evolution with a line of its own counts there" >:: fun _ ->
      assert_that (List.tl haves)
        (equal_to [ ("magnemite", 0, 0); ("magneton", 0, 1) ]) );
    ( "shiny counts: by line, and an unlisted shiny by its own species"
    >:: fun _ ->
      assert_that
        (L.shiny_counts lines census)
        (equal_to [ ("eevee", 1); ("horsea", 2) ]) );
    ( "the census file reads back what was written" >:: fun _ ->
      assert_that
        (L.of_census_json ~where:"" (L.to_census_json census))
        (equal_to (Ok census)) );
    ( "the summary is read for a line's species and its evolutions" >:: fun _ ->
      assert_that
        (List.map (L.checks lines) [ "horsea"; "seadra"; "lapras" ])
        (equal_to [ true; true; false ]) );
  ]

let () = run_test_tt_main ("census ledger" >::: cases)

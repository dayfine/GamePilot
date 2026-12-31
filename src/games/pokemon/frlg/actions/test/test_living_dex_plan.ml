(* Living_dex_plan: dex slot mapping, empty-target move planning, cycle
   breaking through Boxes 4 and 3, Boxes 5-7 past #151, frozen 0x0351 / MIMIEN / party, holding-box
   capacity, and Console B's real census layout. *)

open OUnit2
open Matchers
open Frlg_actions
module P = Living_dex_plan
module E = Box_census_steps

let species_order =
  let path =
    Result.get_ok
      (Repo_io.Repo_files.require
         "src/games/pokemon/frlg/assets/species_names_eng.txt")
  in
  Result.get_ok (Frlg_text.Species_names.load path)

let entry ?(shiny = Some true) box pos species : E.entry =
  { box; walked = box; slot = pos; position = pos; species; shiny }

(* Verify every move targets an empty slot and never touches frozen slots. *)
let verify_moves entries moves =
  let rec step board = function
    | [] -> board
    | (mv : P.move) :: rest ->
        let occupied s =
          List.exists
            (fun (e : E.entry) -> e.box = s.P.box && e.position = s.P.pos)
            board
        in
        if not (occupied mv.from) then
          assert_failure
            (Printf.sprintf "source Box %d pos %d empty" mv.from.box mv.from.pos);
        if occupied mv.to_ then
          assert_failure
            (Printf.sprintf "target Box %d pos %d occupied" mv.to_.box
               mv.to_.pos);
        if List.mem mv.to_.box P.reserved_boxes then
          assert_failure (Printf.sprintf "target Box %d is reserved" mv.to_.box);
        step (P.apply_moves [ mv ] board) rest
  in
  step entries moves

let console_b_sample =
  [
    entry ~shiny:(Some true) (-1) 0 (Some "blastoise");
    entry ~shiny:(Some true) 13 2 (Some "pikachu");
    entry ~shiny:(Some true) 13 10 (Some "magneton");
    entry ~shiny:(Some true) 13 11 (Some "magnemite");
    entry ~shiny:(Some true) 14 0 (Some "lapras");
    entry ~shiny:(Some true) 14 25 (Some "electrode");
    entry ~shiny:(Some true) 14 26 (Some "electrode");
    entry ~shiny:(Some true) 14 28 (Some "zapdos");
    entry ~shiny:(Some true) 1 0 (Some "seadra");
    entry ~shiny:(Some false) 1 3 (Some "mr-mime");
    entry ~shiny:(Some false) 1 4 (Some "farfetchd");
    entry ~shiny:None 3 0 None;
    entry ~shiny:(Some false) 3 1 (Some "rattata");
  ]

let show_slot (s : P.slot) = Printf.sprintf "(%d,%d)" s.box s.pos
let show_slots xs = "[" ^ String.concat "; " (List.map show_slot xs) ^ "]"

let show_int_opt = function
  | None -> "None"
  | Some n -> Printf.sprintf "Some %d" n

let show_move (m : P.move) =
  Printf.sprintf "%s:%s->%s" m.species (show_slot m.from) (show_slot m.to_)

let show_move_res = function
  | Ok m -> "Ok " ^ show_move m
  | Error e -> "Error " ^ e

let show_moves_res = function
  | Ok ms -> "Ok [" ^ String.concat "; " (List.map show_move ms) ^ "]"
  | Error (c, m) -> Printf.sprintf "Error (%s, %s)" c m

let cases =
  [
    ( "dex_slot maps #1, #30, #31, #150 to Boxes 8-12" >:: fun _ ->
      assert_that
        [ P.dex_slot 1; P.dex_slot 30; P.dex_slot 31; P.dex_slot 150 ]
        (equal_to ~printer:show_slots
           [
             { P.box = 8; pos = 0 };
             { P.box = 8; pos = 29 };
             { P.box = 9; pos = 0 };
             { P.box = 12; pos = 29 };
           ]) );
    ( "past #151: Sentret first in Box 5, Raikou Box 6, Deoxys last in Box 7"
    >:: fun _ ->
      let slot sp = Option.get (P.living_dex_slot species_order sp) in
      assert_that
        [ slot "sentret"; slot "steelix"; slot "raikou"; slot "deoxys" ]
        (equal_to ~printer:show_slots
           [
             { P.box = 5; pos = 0 };
             { P.box = 6; pos = 0 };
             { P.box = 6; pos = 24 };
             { P.box = 7; pos = 4 };
           ]) );
    ( "no living-dex slot for Mew or a species no FRLG save holds" >:: fun _ ->
      assert_that
        (List.map (P.living_dex_slot species_order) [ "mew"; "chikorita" ])
        (equal_to
           ~printer:(fun l -> show_slots (List.filter_map Fun.id l))
           [ None; None ]) );
    ( "boxed shinies past #151 go to Boxes 5-7, a non-shiny stays held"
    >:: fun _ ->
      let boxed =
        [
          entry 1 0 (Some "raikou");
          entry 1 1 (Some "gloom");
          entry 2 0 (Some "venonat");
          entry 4 0 (Some "hoppip");
          entry ~shiny:(Some false) 1 2 (Some "sentret");
        ]
      in
      assert_that
        (P.plan ~species_order ~trades:[] boxed)
        (equal_to ~printer:show_moves_res
           (Ok
              [
                {
                  from = { box = 1; pos = 0 };
                  to_ = { box = 6; pos = 24 };
                  species = "raikou";
                };
                {
                  from = { box = 1; pos = 1 };
                  to_ = { box = 9; pos = 13 };
                  species = "gloom";
                };
                {
                  from = { box = 2; pos = 0 };
                  to_ = { box = 9; pos = 17 };
                  species = "venonat";
                };
                {
                  from = { box = 4; pos = 0 };
                  to_ = { box = 5; pos = 18 };
                  species = "hoppip";
                };
              ])) );
    ( "the intake box is Box 4 only" >:: fun _ ->
      let full4 =
        List.init 30 (fun i -> entry ~shiny:(Some false) 4 i (Some "rattata"))
      in
      assert_that
        [ P.intake_box []; P.intake_box full4 ]
        (equal_to
           ~printer:(fun l -> String.concat "," (List.map show_int_opt l))
           [ Some 4; None ]) );
    ( "Mew (#151) has no dex slot" >:: fun _ ->
      assert_that
        (P.species_dex species_order "mew")
        (equal_to ~printer:show_int_opt None) );
    ( "console B sample: shinies filed to 8-12, extras to 1-2, 13-14 empty"
    >:: fun _ ->
      match P.plan ~species_order ~trades:[] console_b_sample with
      | Error (c, m) -> assert_failure (c ^ ": " ^ m)
      | Ok moves ->
          let after = verify_moves console_b_sample moves in
          (* Boxes 13 and 14 are completely empty. *)
          let in_reserved =
            List.filter
              (fun (e : E.entry) -> List.mem e.box P.reserved_boxes)
              after
          in
          assert_that (List.length in_reserved)
            (equal_to ~printer:string_of_int 0);
          (* 0x0351 and non-shiny Mr. Mime stayed put. *)
          assert_that
            (List.exists
               (fun (e : E.entry) ->
                 e.box = 3 && e.position = 0 && e.species = None)
               after)
            (equal_to ~printer:string_of_bool true);
          assert_that
            (List.exists
               (fun (e : E.entry) ->
                 e.box = 1 && e.position = 3 && e.species = Some "mr-mime")
               after)
            (equal_to ~printer:string_of_bool true);
          (* Party Blastoise untouched. *)
          assert_that
            (List.exists
               (fun (e : E.entry) -> e.box = -1 && e.species = Some "blastoise")
               after)
            (equal_to ~printer:string_of_bool true);
          (* Replanning yields zero moves. *)
          assert_that
            (P.plan ~species_order ~trades:[] after)
            (equal_to ~printer:show_moves_res (Ok [])) );
    ( "2-cycle in dex boxes broken through Box 4" >:: fun _ ->
      (* Bulbasaur (#1 -> 8,0) sits at (8,1); Ivysaur (#2 -> 8,1) sits at (8,0). *)
      let swapped =
        [ entry 8 1 (Some "bulbasaur"); entry 8 0 (Some "ivysaur") ]
      in
      match P.plan ~species_order ~trades:[] swapped with
      | Error (c, m) -> assert_failure (c ^ ": " ^ m)
      | Ok moves ->
          assert_that (List.length moves) (equal_to ~printer:string_of_int 3);
          let after = verify_moves swapped moves in
          assert_that
            (P.plan ~species_order ~trades:[] after)
            (equal_to ~printer:show_moves_res (Ok [])) );
    ( "more than 60 holding Pokémon fails as no_room" >:: fun _ ->
      let extras =
        List.init 61 (fun i ->
            entry ~shiny:(Some false) (4 + (i / 30)) (i mod 30) (Some "rattata"))
      in
      match P.plan ~species_order ~trades:[] extras with
      | Error ("no_room", _) -> ()
      | _ -> assert_failure "expected no_room" );
    ( "move JSON round-trip" >:: fun _ ->
      let mv : P.move =
        {
          from = { box = 14; pos = 28 };
          to_ = { box = 12; pos = 24 };
          species = "zapdos";
        }
      in
      assert_that
        (P.move_of_json ~where:"" (P.move_to_json mv))
        (equal_to ~printer:show_move_res (Ok mv)) );
  ]

(* Kadabra in Alakazam's slot (Box 10 pos 4) waits for its trade: no move
   takes it to Kadabra's slot (Box 10 pos 3), empty or held. *)
let trades = [ ("kadabra", "alakazam") ]
let waiting = entry 10 4 (Some "kadabra")

let stays ~trades name entries =
  name >:: fun _ ->
  assert_that
    (P.plan ~species_order ~trades entries)
    (equal_to ~printer:show_moves_res (Ok []))

let waiting_cases =
  [
    stays ~trades "a waiting Kadabra stays, Kadabra's slot empty" [ waiting ];
    stays ~trades "a waiting Kadabra stays, Kadabra's slot held"
      [ waiting; entry 10 3 (Some "kadabra") ];
    ( "with no trade listed, the Kadabra moves to its own slot" >:: fun _ ->
      match P.plan ~species_order ~trades:[] [ waiting ] with
      | Ok [ mv ] -> assert_that mv.to_ (equal_to { P.box = 10; pos = 3 })
      | _ -> assert_failure "expected one move" );
  ]

let unown_cases =
  [
    stays ~trades "an Unown in its letter's slot is not taken for the A"
      [ entry 7 7 (Some "unown") ];
    ( "an Unown of no letter's slot goes to the A's" >:: fun _ ->
      match P.plan ~species_order ~trades [ entry 1 4 (Some "unown") ] with
      | Ok [ mv ] -> assert_that mv.to_ (equal_to { P.box = 5; pos = 27 })
      | _ -> assert_failure "expected one move" );
  ]

let () =
  run_test_tt_main ("living dex plan" >::: cases @ waiting_cases @ unown_cases)

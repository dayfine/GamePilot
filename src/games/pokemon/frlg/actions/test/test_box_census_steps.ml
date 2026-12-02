(* Box_census_steps: the walk of all 14 boxes, the summary opened on a checked
   species (or a slot whose panel names none), and the slots it records. *)

open OUnit2
open Matchers
open Frlg_actions
module P = Box_census_steps
module W = Pc_withdraw_steps

type press = Pc_deposit_steps.press =
  | A
  | B
  | Up
  | Down
  | Left
  | Right
  | Box_title
  | Box_left
  | Box_right
  | Wait
  | Done
  | Fail of string
[@@deriving show]

type entry = P.entry = {
  box : int;
  walked : int;
  slot : int;
  position : int;
  species : string option;
  shiny : bool option;
}
[@@deriving show]

let screen ?species ?panel_empty ?cursor ?label s : P.look =
  {
    box =
      {
        view = { screen = s; cursor };
        label;
        species;
        panel_empty;
        holds_item = Option.map (fun _ -> false) species;
      };
    summary = None;
  }

let to_box =
  [
    screen Overworld;
    screen Text;
    screen Pc_list ~cursor:0 ~label:"BILL'S PC";
    screen Text;
    screen Storage_menu ~cursor:0 ~label:W.withdraw_row;
  ]

let empty_slot = screen Box_grid ~panel_empty:true
let mon s = screen Overworld ~species:s ~panel_empty:false
let unnamed = screen Box_grid ~panel_empty:false

(* A glitch Pokémon's PKMN DATA ("?", a garbled name): no box screen reads. *)
let glitch = screen Overworld ~panel_empty:false

let summary ?(shiny = false) s : P.look =
  { box = (screen Other).box; summary = Some { species = Some s; shiny } }

(* A, DOWN to SUMMARY, A, the info page twice, B, back on the box. *)
let read_summary ?shiny s =
  [
    screen Mon_menu ~cursor:0 ~label:W.mon_withdraw_row;
    screen Mon_menu ~cursor:1 ~label:"SUMMARY";
    summary ?shiny s;
    summary ?shiny s;
    empty_slot;
  ]

let out =
  [
    screen Yes_no ~cursor:0;
    screen Storage_menu ~cursor:0 ~label:W.withdraw_row;
    screen Pc_list ~cursor:0 ~label:"BILL'S PC";
    screen Overworld;
    screen Overworld;
  ]

let run check looks =
  let t, out =
    List.fold_left
      (fun (t, out) l ->
        let t, p = P.next t l in
        (t, p :: out))
      (P.start ~check, [])
      (to_box @ looks)
  in
  (List.filteri (fun i _ -> i >= List.length to_box) (List.rev out), P.entries t)

let presses check looks = fst (run check looks)
let presses_equal = equal_to ~printer:[%show: press list]
let entries_equal = equal_to ~printer:[%show: entry list]
let dratini s = s = "dratini"

let walk =
  List.concat
    (List.init 5 (fun row ->
         List.init 5 (fun _ -> if row mod 2 = 0 then Right else Left)
         @ if row < 4 then [ Down ] else []))

let box_change = [ Box_title; Box_right; Down; Left; Left ]
let slots n = List.init n (fun _ -> empty_slot)
let titles n = List.init n (fun _ -> empty_slot)

(* Every box empty: each walked, the title between them. *)
let all_empty =
  List.concat
    (List.init P.total_boxes (fun b ->
         slots W.box_slots @ if b + 1 < P.total_boxes then titles 4 else []))

(* The looks fed and the census after them, from the PC. *)
let after check looks =
  List.fold_left (fun t l -> fst (P.next t l)) (P.start ~check) (to_box @ looks)

(* A full PC with every summary opened: each slot's PKMN DATA, its summary,
   the title between boxes. *)
let full_pc =
  List.concat
    (List.init P.total_boxes (fun b ->
         List.concat
           (List.init W.box_slots (fun _ ->
                mon "magikarp" :: read_summary "magikarp"))
         @ if b + 1 < P.total_boxes then titles 4 else []))

let entries check looks = snd (run check looks)

module Int_ord = struct
  include Int

  let show = string_of_int
end

let cases =
  [
    ( "a checked species: its summary read, then on from its slot" >:: fun _ ->
      assert_that
        (presses dratini
           ([ mon "magikarp"; mon "dratini" ]
           @ read_summary ~shiny:true "dratini"))
        (presses_equal [ Right; A; Down; A; Wait; B; Right ]) );
    ( "the slots read: PKMN DATA's species, the summary's with its star"
    >:: fun _ ->
      assert_that
        (entries dratini
           ([ mon "magikarp"; mon "dratini" ]
           @ read_summary ~shiny:true "dratini"))
        (entries_equal
           [
             {
               box = 0;
               walked = 0;
               slot = 0;
               position = 0;
               species = Some "magikarp";
               shiny = None;
             };
             {
               box = 0;
               walked = 0;
               slot = 1;
               position = 1;
               species = Some "dratini";
               shiny = Some true;
             };
           ]) );
    ( "a panel naming no species: looked at twice, then its summary" >:: fun _ ->
      assert_that
        (entries
           (fun _ -> false)
           ([ unnamed; unnamed ] @ read_summary "rattata"))
        (entries_equal
           [
             {
               box = 0;
               walked = 0;
               slot = 0;
               position = 0;
               species = Some "rattata";
               shiny = Some false;
             };
           ]) );
    ( "a glitch Pokémon's slot: kept unread, its summary not opened" >:: fun _ ->
      let looks = [ glitch; glitch; empty_slot ] in
      assert_that
        (run (fun _ -> true) looks)
        (pair
           (presses_equal [ Wait; Right; Right ])
           (entries_equal
              [
                {
                  box = 0;
                  walked = 0;
                  slot = 0;
                  position = 0;
                  species = None;
                  shiny = None;
                };
              ])) );
    ( "a Pokémon's menu that never shows: fails, bounded" >:: fun _ ->
      let looks = mon "dratini" :: List.init 30 (fun _ -> glitch) in
      assert_that
        (List.find_opt
           (function Fail _ -> true | _ -> false)
           (presses dratini looks))
        (equal_to ~printer:[%show: press option]
           (Some (Fail "the Pokemon's menu did not show"))) );
    ( "14 empty boxes: RIGHT on the title 13 times, then out" >:: fun _ ->
      assert_that
        (presses (fun _ -> true) (all_empty @ out))
        (presses_equal
           (List.concat
              (List.init (P.total_boxes - 1) (fun _ -> walk @ box_change))
           @ walk @ [ B; B; B; B; Wait; Done ])) );
    ( "a summary on the second row: back on its slot, the walk goes LEFT"
    >:: fun _ ->
      assert_that
        (presses dratini (slots 7 @ [ mon "dratini" ] @ read_summary "dratini"))
        (presses_equal
           [
             Right;
             Right;
             Right;
             Right;
             Right;
             Down;
             Left;
             A;
             Down;
             A;
             Wait;
             B;
             Left;
           ]) );
    ( "every slot of a full PC summarised: within the look budget" >:: fun _ ->
      let t = after (fun _ -> true) full_pc in
      assert_that
        (List.length (to_box @ full_pc))
        (le (module Int_ord) (P.max_looks t)) );
    ( "a Pokémon's menu on another row: fails" >:: fun _ ->
      assert_that
        (presses dratini
           [ mon "dratini"; screen Mon_menu ~cursor:3 ~label:"RELEASE" ])
        (presses_equal [ A; Fail "the Pokemon's menu is not on SUMMARY" ]) );
  ]

let () = run_test_tt_main ("box census steps" >::: cases)

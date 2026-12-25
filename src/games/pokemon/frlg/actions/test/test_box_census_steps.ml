(* Box_census_steps against a fake PC (Fake_pc), and on scripted looks for the
   Pokémon's menus it does not make. *)

open OUnit2
open Matchers
open Frlg_actions
module P = Box_census_steps
module W = Pc_withdraw_steps
module R = Box_census_route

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
  level : int option;
  shiny : bool option;
}
[@@deriving show]

let presses_equal = equal_to ~printer:[%show: press list]
let entries_equal = equal_to ~printer:[%show: entry list]
let strings_equal = equal_to ~printer:[%show: string list]

let entry ?shiny b p species =
  {
    box = b;
    walked = b;
    slot = R.walk_index p;
    position = p;
    species;
    level = None;
    shiny;
  }

let empty_pc_presses =
  [ Wait; Box_title; Box_right ]
  @ List.concat (List.init (P.total_boxes - 2) (fun _ -> [ Wait; Box_right ]))
  @ [ Wait; Down; B; B; B; B; Wait; Done ]

(* Box 0's 1st and 8th slots, box 3's 30th, box 13's 13th. *)
let scattered =
  [
    (0, 0, Fake_pc.Mon ("magikarp", false));
    (0, 7, Fake_pc.Mon ("dratini", true));
    (3, 29, Fake_pc.Mon ("oddish", false));
    (13, 12, Fake_pc.Mon ("pikachu", false));
  ]

module Int_ord = struct
  include Int

  let show = string_of_int
end

let cases =
  [
    ( "an empty PC: each box's grid read, RIGHT on the title, then out"
    >:: fun _ ->
      let pc = Fake_pc.make [] in
      let presses, _, _ = Fake_pc.census pc in
      assert_that
        (presses, pc.Fake_pc.errors)
        (pair (presses_equal empty_pc_presses) (strings_equal [])) );
    ( "a scattered PC: every Pokémon read, by its walked box and slot"
    >:: fun _ ->
      let pc = Fake_pc.make scattered in
      let _, entries, _ = Fake_pc.census pc in
      assert_that
        (entries, pc.Fake_pc.errors)
        (pair
           (entries_equal
              [
                entry 0 0 (Some "magikarp");
                entry 0 7 (Some "dratini");
                entry 3 29 (Some "oddish");
                entry 13 12 (Some "pikachu");
              ])
           (strings_equal [])) );
    ( "a scattered PC: the hand goes only to the occupied slots" >:: fun _ ->
      let presses, _, _ = Fake_pc.census (Fake_pc.make scattered) in
      let moves =
        List.filter
          (function Up | Down | Left | Right -> true | _ -> false)
          presses
      in
      (* Box 0: from slot 0, DOWN and RIGHT to 7; box 3: DOWN off the title to
         slot 2, DOWN 4 times, RIGHT 3 times to 29; box 13: DOWN to 2, DOWN
         twice, LEFT twice to 12. A full walk moves 445 times. *)
      assert_that (List.length moves) (equal_to ~printer:string_of_int 15) );
    ( "a checked species: its summary read, the walk goes on from its slot"
    >:: fun _ ->
      let pc = Fake_pc.make scattered in
      let _, entries, _ = Fake_pc.census ~check:(fun s -> s = "dratini") pc in
      assert_that
        (List.nth entries 1, pc.Fake_pc.errors)
        (pair
           (equal_to ~printer:show_entry
              (entry ~shiny:true 0 7 (Some "dratini")))
           (strings_equal [])) );
    ( "an egg: its summary opened; a glitch Pokémon: kept unread" >:: fun _ ->
      let pc = Fake_pc.make [ (2, 4, Fake_pc.Egg); (2, 5, Fake_pc.Glitch) ] in
      let _, entries, _ = Fake_pc.census pc in
      assert_that entries
        (entries_equal [ entry ~shiny:false 2 4 (Some "egg"); entry 2 5 None ])
    );
    ( "a slot the grid misreads: visited, PKMN DATA empty, no entry" >:: fun _ ->
      let pc = Fake_pc.make ~ghosts:[ (5, 14) ] [] in
      let presses, entries, _ = Fake_pc.census pc in
      assert_that
        (entries, List.length presses > List.length empty_pc_presses)
        (pair (entries_equal []) (equal_to ~printer:string_of_bool true)) );
    ( "a grid that never settles: every slot of every box visited" >:: fun _ ->
      let pc = Fake_pc.make ~flicker:true scattered in
      let presses, entries, _ = Fake_pc.census pc in
      assert_that
        (List.length entries, (List.length presses > 400, pc.Fake_pc.errors))
        (pair
           (equal_to ~printer:string_of_int 4)
           (pair (equal_to ~printer:string_of_bool true) (strings_equal []))) );
    ( "every slot of a full PC summarised: within the look budget" >:: fun _ ->
      let full =
        List.concat
          (List.init P.total_boxes (fun b ->
               List.init 30 (fun p -> (b, p, Fake_pc.Mon ("magikarp", false)))))
      in
      let pc = Fake_pc.make full in
      let presses, entries, t = Fake_pc.census ~check:(fun _ -> true) pc in
      assert_that
        (List.length entries, (List.rev presses |> List.hd, pc.Fake_pc.errors))
        (pair
           (equal_to ~printer:string_of_int (P.total_boxes * 30))
           (pair (equal_to ~printer:show_press Done) (strings_equal [])));
      assert_that pc.Fake_pc.looks (le (module Int_ord) (P.max_looks t)) );
  ]

let opening_presses =
  List.fold_left
    (fun (t, out) l ->
      let t, p = P.next t l in
      (t, p :: out))
    (P.start ~check:(fun _ -> false), [])
    Fake_pc.to_box
  |> snd |> List.rev

(* Scripted looks, for screens the fake PC does not make. *)
let scripted check looks =
  List.fold_left
    (fun (t, out) l ->
      let t, p = P.next t l in
      (t, p :: out))
    (P.start ~check, [])
    (Fake_pc.to_box @ looks)
  |> snd |> List.rev
  |> List.filteri (fun i _ -> i >= List.length Fake_pc.to_box)

let dratini_first =
  Fake_pc.look_of Overworld ~species:"dratini" ~panel_empty:false
    ~grid:(List.init 30 (fun p -> p = 0))

(* A full party: console A, 2026-12-24, whose census pressed A on WITHDRAW
   POKéMON, was told "Can't take any more POKéMON." and waited on the storage
   menu until it was stopped by hand. *)
let full_party_cases =
  [
    ( "the opening goes past WITHDRAW and DEPOSIT to MOVE POKéMON" >:: fun _ ->
      assert_that opening_presses
        (presses_equal [ A; Wait; A; Wait; Down; Down; A ]) );
    ( "a storage menu instead of the box screen: fails, naming it" >:: fun _ ->
      let looks =
        List.init 30 (fun _ ->
            Fake_pc.look_of Storage_menu ~cursor:0 ~label:W.withdraw_row)
      in
      assert_that
        (scripted (fun _ -> false) looks
        |> List.filteri (fun i _ -> i < 20)
        |> List.rev |> List.hd)
        (equal_to ~printer:show_press
           (Fail "the box screen did not show in 20 looks: storage menu")) );
    ( "a message for a few looks: waited out, then the grid read" >:: fun _ ->
      let looks =
        List.init 9 (fun _ -> Fake_pc.look_of Text)
        @ [ dratini_first; dratini_first ]
      in
      assert_that
        (scripted (fun s -> s = "dratini") looks |> List.rev |> List.hd)
        (equal_to ~printer:show_press A) );
  ]

let menu_cases =
  [
    ( "a Pokémon's menu on another row: fails" >:: fun _ ->
      assert_that
        (scripted
           (fun s -> s = "dratini")
           [ dratini_first; dratini_first; Fake_pc.menu_look 4 "RELEASE" ])
        (presses_equal [ Wait; A; Fail "the Pokemon's menu is not on SUMMARY" ])
    );
    ( "a Pokémon's menu that never shows: fails, bounded" >:: fun _ ->
      let looks =
        [ dratini_first; dratini_first ]
        @ List.init 30 (fun _ -> Fake_pc.look_of Overworld ~panel_empty:false)
      in
      assert_that
        (List.find_opt
           (function Fail _ -> true | _ -> false)
           (scripted (fun s -> s = "dratini") looks))
        (equal_to ~printer:[%show: press option]
           (Some (Fail "the Pokemon's menu did not show"))) );
  ]

let () =
  run_test_tt_main
    ("box census steps" >::: cases @ full_party_cases @ menu_cases)

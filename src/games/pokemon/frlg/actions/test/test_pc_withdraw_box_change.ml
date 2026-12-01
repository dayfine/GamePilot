(* pc_withdraw's change of box: at a box's last slot START takes the hand to
   the box title, it scrolls there with LEFT or RIGHT (L and R scroll only in Button
   Mode LR; in HELP mode L opens the help), comes DOWN onto slot 2 and goes
   LEFT twice to slot 0. A scripted box: every slot empty, the title looks
   like the grid with an empty panel. *)

open OUnit2
open Matchers
open Frlg_actions
module P = Pc_withdraw_steps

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

let look ?species ?panel_empty ?holds_item ?cursor ?label screen : P.look =
  { view = { screen; cursor }; label; species; panel_empty; holds_item }

let to_box =
  [
    look Overworld;
    look Text;
    look Pc_list ~cursor:0 ~label:"BILL'S PC";
    look Text;
    look Storage_menu ~cursor:0 ~label:P.withdraw_row;
  ]

let empty_slot = look Box_grid ~panel_empty:true

(* The hand on the box title: the grid, PKMN DATA flat. *)
let title = empty_slot
let help = look Other

let horsea =
  look Box_grid ~species:"horsea" ~panel_empty:false ~holds_item:false

(* The presses for the looks after the box opens. *)
let presses start looks =
  let _, out =
    List.fold_left
      (fun (t, out) l ->
        let t, p = P.next t l in
        (t, p :: out))
      (start, []) (to_box @ looks)
  in
  List.filteri (fun i _ -> i >= List.length to_box) (List.rev out)

let presses_equal = equal_to ~printer:[%show: press list]
let start = P.start_for_species "horsea"

(* One box walked from slot 0: RIGHT along even rows, LEFT along odd ones,
   DOWN at a row's end. *)
let walk =
  List.concat
    (List.init 5 (fun row ->
         List.init 5 (fun _ -> if row mod 2 = 0 then Right else Left)
         @ if row < 4 then [ Down ] else []))

let to_title = [ Box_title ]
let into_box = [ Down; Left; Left ]
let slots n = List.init n (fun _ -> empty_slot)
let titles n = List.init n (fun _ -> title)

let not_found =
  "no horsea holding nothing in the box the PC opened on, the box before it, \
   the box after it, the other 11"

let cases =
  [
    ( "box before: START to the title, LEFT, DOWN and LEFT twice to slot 0"
    >:: fun _ ->
      assert_that
        (presses start (slots P.box_slots @ titles 4 @ [ horsea ]))
        (presses_equal (walk @ to_title @ [ Box_left ] @ into_box @ [ A ])) );
    ( "box after: RIGHT twice on the title, from the box before" >:: fun _ ->
      assert_that
        (presses start
           (slots P.box_slots @ titles 4 @ slots P.box_slots @ titles 5
          @ [ horsea ]))
        (presses_equal
           (walk @ to_title @ [ Box_left ] @ into_box @ walk @ to_title
          @ [ Box_right; Box_right ] @ into_box @ [ A ])) );
    ( "a screen off the box mid-change is waited for, the change goes on"
    >:: fun _ ->
      assert_that
        (presses start
           (slots P.box_slots @ titles 1 @ [ help ] @ titles 3 @ [ horsea ]))
        (presses_equal
           (walk @ to_title @ [ Box_left; Wait ] @ into_box @ [ A ])) );
    ( "14 boxes of nothing: before, after, then RIGHT through the rest, then \
       fails naming them"
    >:: fun _ ->
      let rest = List.init 11 (fun _ -> titles 4 @ slots P.box_slots) in
      let walk_rest =
        List.init 11 (fun _ -> to_title @ [ Box_right ] @ into_box @ walk)
      in
      assert_that
        (presses start
           (slots P.box_slots @ titles 4 @ slots P.box_slots @ titles 5
          @ slots P.box_slots @ List.concat rest))
        (presses_equal
           (walk @ to_title @ [ Box_left ] @ into_box @ walk @ to_title
          @ [ Box_right; Box_right ] @ into_box @ walk @ List.concat walk_rest
          @ [ Fail not_found ])) );
  ]

let () = run_test_tt_main ("pc withdraw box change" >::: cases)

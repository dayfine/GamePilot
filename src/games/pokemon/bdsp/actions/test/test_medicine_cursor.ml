(* Unit tests for Medicine_cursor on a fake list: seven rows shown, a row of
   context kept above and below the cursor, the cursor wherever the last heal
   left it, and a list that wraps at its ends or stops there. *)

open OUnit2
open Matchers
open Bdsp_actions
module MC = Medicine_cursor

type fake = {
  items : string array;
  mutable cursor : int;
  mutable top : int;
  wraps : bool;
  mutable presses : MC.direction list;
}

let rows = 7

(* Console A's pocket's first sixteen items (2026-11-29). *)
let pocket =
  [|
    "Potion";
    "Fresh Water";
    "Super Potion";
    "Hyper Potion";
    "Max Potion";
    "Full Restore";
    "Revive";
    "Max Revive";
    "Moomoo Milk";
    "Antidote";
    "Paralyze Heal";
    "Burn Heal";
    "Ice Heal";
    "Awakening";
    "Full Heal";
    "Ether";
  |]

let scroll f =
  let max_top = max 0 (Array.length f.items - rows) in
  if f.cursor < f.top + 1 then f.top <- max 0 (f.cursor - 1)
  else if f.cursor > f.top + rows - 2 then
    f.top <- min max_top (f.cursor - rows + 2)

let fake ?(wraps = false) ?(items = pocket) cursor =
  let f = { items; cursor; top = 0; wraps; presses = [] } in
  scroll f;
  f

let press f dir =
  let n = Array.length f.items in
  let c = f.cursor + match dir with MC.Up -> -1 | MC.Down -> 1 in
  f.cursor <-
    (if c < 0 then if f.wraps then n - 1 else 0
     else if c >= n then if f.wraps then 0 else n - 1
     else c);
  f.presses <- dir :: f.presses;
  scroll f

let view f name : Bdsp_readers.Medicine_list.view =
  let shown k =
    let i = f.top + k in
    i < Array.length f.items && f.items.(i) = name
  in
  {
    cursor = f.cursor - f.top;
    item = List.find_opt shown (List.init rows Fun.id);
  }

let game_steps f name : MC.game_steps =
  { read_list = (fun () -> Some (view f name)); press = press f; log = ignore }

let on ~msg f name =
  assert_that f.items.(f.cursor) (equal_to ~msg ~printer:Fun.id name)

let is_ok = equal_to ~printer:(function Ok () -> "Ok" | Error e -> e) (Ok ())
let select f name ~first = MC.select (game_steps f name) ~name ~first

(* testing-10's second heal: the Bag opens on Full Restore, which the catcher
   reached from the top the first time. *)
let test_remembered_on_it _ =
  let f = fake 5 in
  assert_that (select f "Full Restore" ~first:MC.Down) is_ok;
  on ~msg:"stays" f "Full Restore";
  assert_that (List.length f.presses) (equal_to ~printer:string_of_int 0)

let test_remembered_below _ =
  let f = fake 10 in
  assert_that (select f "Max Potion" ~first:MC.Up) is_ok;
  on ~msg:"up to Max Potion" f "Max Potion"

(* Off screen, looking the wrong way first: the end stops the cursor or it
   wraps, and either way the medicine is found. *)
let from_bottom ~wraps _ =
  let f = fake ~wraps (Array.length pocket - 1) in
  assert_that (select f "Full Restore" ~first:MC.Down) is_ok;
  on ~msg:"found" f "Full Restore"

let test_not_held _ =
  let f = fake 3 in
  match select f "Max Elixir" ~first:MC.Down with
  | Ok () -> assert_failure "found an item the list does not hold"
  | Error e ->
      assert_that e
        (equal_to ~printer:Fun.id
           "BDSP: no Max Elixir on the Medicine list after 90 presses both \
            ways (used up, or not in the Medicine pocket); nothing used")

let test_no_list _ =
  let steps : MC.game_steps =
    { read_list = (fun () -> None); press = (fun _ -> ()); log = ignore }
  in
  assert_that
    (MC.select steps ~name:"Full Restore" ~first:MC.Down)
    (equal_to
       ~printer:(function Ok () -> "Ok" | Error e -> e)
       (Error
          "BDSP: the Medicine list did not show while looking for Full Restore"))

(* The guard before each A: the cursor moved off (or never reached) the
   medicine. *)
let test_check _ =
  let f = fake 4 in
  let steps = game_steps f "Full Restore" in
  assert_that
    (MC.check steps ~name:"Full Restore")
    (equal_to
       ~printer:(function Ok () -> "Ok" | Error e -> e)
       (Error
          "BDSP: the cursor is on row 4, Full Restore is on row 5; Full \
           Restore not used"));
  press f MC.Down;
  assert_that (MC.check steps ~name:"Full Restore") is_ok;
  let f = fake 13 in
  assert_that
    (MC.check (game_steps f "Full Restore") ~name:"Full Restore")
    (equal_to
       ~printer:(function Ok () -> "Ok" | Error e -> e)
       (Error
          "BDSP: the cursor is on row 5, Full Restore is not shown; Full \
           Restore not used"))

let test_toward _ =
  let dir = function MC.Up -> "Up" | MC.Down -> "Down" in
  assert_that
    (MC.toward ~cursor_row:0 ~item_row:5)
    (equal_to ~printer:dir MC.Down);
  assert_that
    (MC.toward ~cursor_row:5 ~item_row:4)
    (equal_to ~printer:dir MC.Up);
  assert_that
    (MC.toward ~cursor_row:5 ~item_row:5)
    (equal_to ~printer:dir MC.Up)

let () =
  run_test_tt_main
    ("medicine_cursor"
    >::: [
           "remembered on the medicine" >:: test_remembered_on_it;
           "remembered below it" >:: test_remembered_below;
           "from the bottom, no wrap" >:: from_bottom ~wraps:false;
           "from the bottom, wrapping" >:: from_bottom ~wraps:true;
           "not held" >:: test_not_held;
           "no list" >:: test_no_list;
           "check before A" >:: test_check;
           "toward" >:: test_toward;
         ])

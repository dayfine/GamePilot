(* Tm_case_list on a fake TM Case that scrolls as FireRed's list menu does: the
   cursor walks down to the window's fourth row, then the list moves under it
   until its last rows show, and the cursor walks on to the bottom row. The
   fake records the taps and the row chosen. *)

open OUnit2
open Matchers
open Frlg_actions

type case = {
  items : string array;  (** list rows from the top; "CLOSE" last *)
  mutable cursor : int;  (** the cursor's list row *)
  mutable top : int;  (** the list row on the window's top row *)
  mutable taps : int;
  mutable chosen : string option;
}

let shown = Tm_case_list.window.shown_rows
let stop = Tm_case_list.window.scroll_row

let case_of items =
  {
    items = Array.of_list (items @ [ "CLOSE" ]);
    cursor = 0;
    top = 0;
    taps = 0;
    chosen = None;
  }

let tap c =
  let last = Array.length c.items - 1 in
  c.taps <- c.taps + 1;
  if c.cursor < last then (
    c.cursor <- c.cursor + 1;
    if c.cursor - c.top > stop && c.top + shown <= last then c.top <- c.top + 1)

let read c row =
  let k = c.top + row in
  if k < Array.length c.items && c.items.(k) <> "CLOSE" then Some c.items.(k)
  else None

let game_steps c : Tm_case_list.game_steps =
  {
    tap_down =
      (fun n ->
        for _ = 1 to n do
          tap c
        done);
    read_row = read c;
    choose = (fun () -> c.chosen <- Some c.items.(c.cursor));
  }

let hms = [ "cut"; "fly"; "surf"; "strength"; "waterfall" ]
let tms = List.init 20 (fun i -> Printf.sprintf "tm-move-%02d" (i + 1))
let chosen c = Option.value c.chosen ~default:"nothing"

let test_first_page_bottom_row _ =
  (* Console B, 2026-12-10: HM07 WATERFALL on the first page's bottom row. *)
  let c = case_of (hms @ tms) in
  assert_that
    (Tm_case_list.choose (game_steps c) "waterfall")
    (is_ok_and_holds (equal_to 4));
  assert_that (chosen c) (equal_to "waterfall");
  assert_that c.taps (equal_to 4)

let test_later_page _ =
  let c = case_of (hms @ tms) in
  assert_that
    (Tm_case_list.choose (game_steps c) "tm-move-12")
    (is_ok_and_holds (equal_to 16));
  assert_that (chosen c) (equal_to "tm-move-12");
  assert_that c.taps (equal_to 16)

let test_last_before_close _ =
  let c = case_of (hms @ tms) in
  assert_that
    (Tm_case_list.choose (game_steps c) "tm-move-20")
    (is_ok_and_holds (equal_to 24));
  assert_that (chosen c) (equal_to "tm-move-20")

let test_short_list _ =
  let c = case_of [ "cut"; "fly" ] in
  assert_that
    (Tm_case_list.choose (game_steps c) "fly")
    (is_ok_and_holds (equal_to 1));
  assert_that (chosen c) (equal_to "fly")

let test_missing _ =
  let c = case_of (hms @ tms) in
  assert_that
    (Tm_case_list.choose (game_steps c) "dive")
    (is_error_and_holds
       (equal_to ~printer:Fun.id "TM/HM for dive not found in TM Case"));
  assert_that c.chosen (equal_to None)

let test_tm_case_taps_to_reveal _ =
  let reveal = Frlg_menu_cursor.List_menu_scroll.taps_to_reveal in
  assert_that
    (List.map (reveal Tm_case_list.window) [ 0; 4; 5; 9 ])
    (equal_to [ 0; 0; 4; 8 ])

let () =
  run_test_tt_main
    ("tm_case_list"
    >::: [
           "first page, bottom row (HM07)" >:: test_first_page_bottom_row;
           "a later page" >:: test_later_page;
           "the last row before CLOSE" >:: test_last_before_close;
           "a list shorter than the window" >:: test_short_list;
           "missing: not found" >:: test_missing;
           "taps to reveal" >:: test_tm_case_taps_to_reveal;
         ])

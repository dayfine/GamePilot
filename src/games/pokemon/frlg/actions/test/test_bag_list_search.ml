(* Bag_list_search.find over a fake list that scrolls as the game's does; its
   picture can lag a scroll, and a tap can be lost. *)

open OUnit2
open Matchers
module S = Frlg_actions.Bag_list_search

(* Console A's Key Items when the Coin Case was passed unread. *)
let key_items =
  [
    "TEACHY TV";
    "TM CASE";
    "DOME FOSSIL";
    "FAME CHECKER";
    "S.S. TICKET";
    "BICYCLE";
    "LIFT KEY";
    "SILPH SCOPE";
    "TEA";
    "POK\xc3\xa9 FLUTE";
    "COIN CASE";
    "CANCEL";
  ]

(* The first list row on the screen after [taps]: the cursor stops on the
   fourth row, the list on its last six. *)
let top_after taps = max 0 (min (taps - 3) (List.length key_items - 6))

(* The first [stale] reads after a tap show [stale_text] of the row before it,
   after the [late]-th batch of taps only when that is given; the [lost]-th
   batch of taps is not taken. *)
let list_steps ?(stale = 0) ?(stale_text = Option.some) ?late ?lost () :
    S.game_steps =
  let taps = ref 0 and shown = ref 0 and old_reads = ref 0 and batch = ref 0 in
  {
    read_row =
      (fun row ->
        let text = List.nth key_items (!shown + row) in
        if !old_reads > 0 then (
          decr old_reads;
          if !old_reads = 0 then shown := top_after !taps;
          stale_text text)
        else Some text);
    tap_down =
      (fun n ->
        incr batch;
        if Some !batch <> lost then taps := !taps + n;
        let lags = Option.fold late ~none:true ~some:(Int.equal !batch) in
        old_reads := if lags then stale else 0;
        if !old_reads = 0 then shown := top_after !taps);
    wait_reread = ignore;
  }

let find ?stale ?stale_text ?late ?lost name =
  S.find (list_steps ?stale ?stale_text ?late ?lost ()) name

let printer : S.found -> string = function
  | Found { index; row } -> Printf.sprintf "Found %d on row %d" index row
  | Absent -> "Absent"
  | Unread -> "Unread"

let found = equal_to ~printer
let coin_case = S.Found { index = 10; row = 5 }

let test_found _ =
  assert_that (find "DOME FOSSIL") (found (S.Found { index = 2; row = 2 }));
  assert_that (find "COIN CASE") (found coin_case);
  assert_that (find "OLD ROD") (found S.Absent)

let test_a_picture_from_before_the_scroll_passes_no_item _ =
  assert_that (find ~stale:1 "COIN CASE") (found coin_case);
  assert_that (find ~stale:3 "COIN CASE") (found coin_case)

(* The fifth scroll is the one that shows the Coin Case. *)
let test_one_late_picture_passes_no_item _ =
  assert_that (find ~stale:1 ~late:5 "COIN CASE") (found coin_case)

let test_a_row_unread_during_the_scroll_is_read_again _ =
  let stale_text _ = None in
  assert_that (find ~stale:2 ~stale_text "COIN CASE") (found coin_case);
  assert_that (find ~stale:99 ~stale_text "COIN CASE") (found S.Unread)

let test_a_lost_tap_passes_no_item _ =
  match find ~lost:3 "COIN CASE" with
  | S.Found { row; _ } -> assert_that row (equal_to ~printer:string_of_int 5)
  | (S.Absent | S.Unread) as other -> assert_that other (found coin_case)

let names_printer = function
  | Some names -> String.concat ", " names
  | None -> "None"

let test_names_down_to_cancel _ =
  let names = equal_to ~printer:names_printer in
  let all = List.filter (( <> ) S.cancel) key_items in
  assert_that (S.names (list_steps ())) (names (Some all));
  assert_that (S.names (list_steps ~stale:3 ())) (names (Some all));
  let stale_text _ = None in
  assert_that (S.names (list_steps ~stale:99 ~stale_text ())) (names None)

let () =
  run_test_tt_main
    ("bag_list_search"
    >::: [
           "found on a shown row, past a scroll, or absent" >:: test_found;
           "a picture from before the scroll passes no item"
           >:: test_a_picture_from_before_the_scroll_passes_no_item;
           "one late picture among prompt ones passes no item"
           >:: test_one_late_picture_passes_no_item;
           "a row unread during the scroll is read again"
           >:: test_a_row_unread_during_the_scroll_is_read_again;
           "every name down to CANCEL, or none when a row does not read"
           >:: test_names_down_to_cancel;
           "a lost tap passes no item" >:: test_a_lost_tap_passes_no_item;
         ])

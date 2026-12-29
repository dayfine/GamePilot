(* Heal_item_search over a fake Items pocket that keeps its cursor: how often a
   battle's heals read the pocket or search it from its top. *)

open OUnit2
open Matchers
module H = Frlg_actions.Heal_item_search

let heals = [ "full-restore"; "hyper-potion"; "super-potion"; "potion" ]
let medicines = "parlyz-heal" :: heals

type pocket = {
  mutable items : string list;
  mutable cursor : string;
  mutable reads : int;
  mutable searches : int;
}

(* The LeafGreen bag of 2026-12-28 (Misty): neither of the two best heals. *)
let pocket ?(cursor = "antidote") () =
  {
    items = [ "antidote"; "parlyz-heal"; "potion"; "repel"; "super-potion" ];
    cursor;
    reads = 0;
    searches = 0;
  }

let steps ?(readable = true) p : H.game_steps =
  {
    at_cursor = (fun item -> p.cursor = item);
    read_held =
      (fun items ->
        p.reads <- p.reads + 1;
        p.cursor <- "";
        if readable then Some (List.filter (fun i -> List.mem i p.items) items)
        else None);
    select =
      (fun item ->
        if p.cursor <> item then p.searches <- p.searches + 1;
        let found = List.mem item p.items in
        p.cursor <- (if found then item else "");
        found);
  }

let chosen = equal_to ~printer:(Option.value ~default:"none")
let times = equal_to ~printer:string_of_int
let choose steps memory = H.choose steps memory ~medicines

let test_a_repeat_heal_goes_straight _ =
  let p = pocket () in
  let steps = steps p and memory = H.fresh_memory () in
  assert_that (choose steps memory heals) (chosen (Some "super-potion"));
  assert_that p.reads (times 1);
  assert_that p.searches (times 1);
  assert_that (choose steps memory heals) (chosen (Some "super-potion"));
  assert_that p.reads (times 1);
  assert_that p.searches (times 1)

let test_best_under_the_cursor_is_not_read_for _ =
  let p = pocket ~cursor:"super-potion" () in
  assert_that
    (choose (steps p) (H.fresh_memory ()) [ "super-potion"; "potion" ])
    (chosen (Some "super-potion"));
  assert_that p.reads (times 0)

let test_the_last_one_used_up _ =
  let p = pocket () in
  let steps = steps p and memory = H.fresh_memory () in
  ignore (choose steps memory heals);
  p.items <- List.filter (( <> ) "super-potion") p.items;
  p.cursor <- "repel";
  assert_that (choose steps memory heals) (chosen (Some "potion"));
  p.items <- List.filter (( <> ) "potion") p.items;
  p.cursor <- "repel";
  assert_that (choose steps memory heals) (chosen None)

let test_nothing_held_leaves_no_candidate _ =
  let p = pocket () in
  let memory = H.fresh_memory () in
  let wanted = [ "full-restore"; "hyper-potion" ] in
  assert_that (List.length (H.candidates memory wanted)) (times 2);
  assert_that (choose (steps p) memory wanted) (chosen None);
  assert_that (List.length (H.candidates memory wanted)) (times 0)

let test_an_unread_pocket_is_searched_item_by_item _ =
  let p = pocket () in
  assert_that
    (choose (steps ~readable:false p) (H.fresh_memory ()) heals)
    (chosen (Some "super-potion"));
  assert_that p.searches (times 3)

let () =
  run_test_tt_main
    ("heal_item_search"
    >::: [
           "a repeat heal goes straight to the cursor's item"
           >:: test_a_repeat_heal_goes_straight;
           "the best item under the cursor: the pocket is not read"
           >:: test_best_under_the_cursor_is_not_read_for;
           "the last one used up: the next best, then none"
           >:: test_the_last_one_used_up;
           "nothing held: no candidate left, the bag stays closed"
           >:: test_nothing_held_leaves_no_candidate;
           "an unread pocket is searched item by item"
           >:: test_an_unread_pocket_is_searched_item_by_item;
         ])

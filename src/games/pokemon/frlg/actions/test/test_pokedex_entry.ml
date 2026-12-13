(* Pokedex_entry on a fake list that moves as pret's list_menu.c moves the
   Pokédex's (9 rows shown; DOWN keeps the arrow on row 5 while the list can
   scroll, UP on row 3; RIGHT and LEFT nine of those): the entry read, the
   moves it took and the hold it picks for a gap. *)

open Frlg_actions

type list_state = { mutable top : int; mutable row : int }

let shown_rows = 9
let down_row = 5
let up_row = 3

(* The list of numbers 1..[highest]: one step down or up. *)
let down l ~count =
  if l.top + l.row < count - 1 then
    if l.row < down_row || l.top >= count - shown_rows then l.row <- l.row + 1
    else l.top <- l.top + 1

let up l =
  if l.top + l.row > 0 then
    if l.row > up_row || l.top = 0 then l.row <- l.row - 1
    else l.top <- l.top - 1

let move l ~count = function
  | Wire.Down -> down l ~count
  | Wire.Up -> up l
  | Wire.Right ->
      for _ = 1 to shown_rows do
        down l ~count
      done
  | Wire.Left ->
      for _ = 1 to shown_rows do
        up l
      done
  | _ -> ()

(* The save: the highest number seen, the seen and caught numbers' names; every
   [lose]th tap lost when [lose] > 0; [reads] false: no look reads; a hold
   pages [hold_off] times more than {!Pokedex_entry.hold_ms} says. *)
type save = {
  highest : int;
  seen : (int * string) list;
  caught : int list;
  lose : int;
  reads : bool;
  hold_off : int;
}

(* What the read did on the list: the holds and the taps. *)
type moves = { mutable holds : int list; mutable taps : int }

let paged save ~ms =
  let pages = ref 0 in
  while Pokedex_entry.hold_ms ~pages:(!pages + 1) <= ms do
    incr pages
  done;
  !pages + save.hold_off

let fake_game_steps save calls moves : Pokedex_entry.game_steps =
  let l = { top = 0; row = 0 } in
  let call c = calls := c :: !calls in
  let number_at row = l.top + row + 1 in
  {
    open_list = (fun () -> call "open");
    look =
      (fun () ->
        if save.reads then Some { row = l.row; number = number_at l.row }
        else None);
    tap =
      (fun b ->
        moves.taps <- moves.taps + 1;
        if save.lose = 0 || moves.taps mod save.lose <> 0 then
          move l ~count:save.highest b);
    hold_right =
      (fun ~ms ->
        moves.holds <- moves.holds @ [ ms ];
        for _ = 1 to paged save ~ms do
          move l ~count:save.highest Wire.Right
        done);
    entry_on =
      (fun ~row ~name ->
        let n = number_at row in
        match List.assoc_opt n save.seen with
        | Some shown when shown = name ->
            Some (if List.mem n save.caught then Caught else Seen)
        | Some _ -> None
        | None -> Some Not_seen);
    close_list = (fun () -> call "close");
    log = (fun line -> call line);
  }

let save =
  {
    highest = 149;
    seen = [ (7, "SQUIRTLE"); (130, "GYARADOS"); (149, "DRAGONITE") ];
    caught = [ 7 ];
    lose = 0;
    reads = true;
    hold_off = 0;
  }

let national = { save with highest = 386; seen = [ (243, "RAIKOU") ] }

(* The entry read, and whether the list was closed after it. *)
let read_moves save ~number ~name =
  let calls = ref [] and moves = { holds = []; taps = 0 } in
  let result =
    match
      Pokedex_entry.read_with (fake_game_steps save calls moves) ~number ~name
    with
    | Ok e -> Pokedex_entry.entry_name e
    | Error e -> "error: " ^ e
  in
  let calls = List.rev !calls in
  let closed = List.nth_opt calls (List.length calls - 1) = Some "close" in
  (Printf.sprintf "%s%s" result (if closed then "" else " (not closed)"), moves)

let read save ~number ~name = fst (read_moves save ~number ~name)

(* The read and the moves it took: its holds' lengths and its taps. *)
let read_with_moves save ~number ~name =
  let result, moves = read_moves save ~number ~name in
  Printf.sprintf "%s; holds [%s], %d taps" result
    (String.concat "; " (List.map string_of_int moves.holds))
    moves.taps

let entry_cases =
  [
    ("No129 dashes", (save, 129, "MAGIKARP"), "not seen");
    ("No130 seen", (save, 130, "GYARADOS"), "seen");
    ("No007 caught", (save, 7, "SQUIRTLE"), "caught");
    ("No149 the last", (save, 149, "DRAGONITE"), "seen");
    ("No150 past the list's end", (save, 150, "MEWTWO"), "not seen");
    ("every third tap lost", ({ save with lose = 3 }, 130, "GYARADOS"), "seen");
    ( "a name on the row that is not the species'",
      (save, 130, "MAGIKARP"),
      "error: No130's row shows neither MAGIKARP nor dashes" );
    ( "nothing reads",
      ({ save with reads = false }, 130, "GYARADOS"),
      "error: the list's arrow and number did not read" );
  ]

(* No001 to No243: a hold for 27 pages to No244, then UP. *)
let move_cases =
  [
    ( "No100: 11 pages, taps only",
      ({ national with seen = [ (100, "VOLTORB") ] }, 100, "VOLTORB"),
      "seen; holds [], 11 taps" );
    ( "No130: a hold for 14 pages to No127, then DOWN",
      (save, 130, "GYARADOS"),
      "seen; holds [3350], 3 taps" );
    ( "No243: the hold pages as measured, then UP",
      (national, 243, "RAIKOU"),
      "seen; holds [5643], 1 taps" );
    ( "No243: the hold pages once more: LEFT, then UP",
      ({ national with hold_off = 1 }, 243, "RAIKOU"),
      "seen; holds [5643], 2 taps" );
    ( "No243: the hold pages once fewer: RIGHT, then UP",
      ({ national with hold_off = -1 }, 243, "RAIKOU"),
      "seen; holds [5643], 2 taps" );
    ( "No243: every second tap lost after a hold a page over",
      ({ national with hold_off = 1; lose = 2 }, 243, "RAIKOU"),
      "seen; holds [5643], 3 taps" );
  ]

let hold_cases =
  [
    ("11 pages: under the holds measured", 11 * 9, "none");
    ("No001 to No130: 14 pages", 129, "3350 ms");
    ("No001 to No243: 27 pages, to No244", 242, "5643 ms");
  ]

let hold_text = function Some ms -> Printf.sprintf "%d ms" ms | None -> "none"

let entry_test (name, (save, number, species), expectation) =
  {
    Table_test.name;
    input = (fun () -> read save ~number ~name:species);
    expectation;
  }

let move_test (name, (save, number, species), expectation) =
  {
    Table_test.name;
    input = (fun () -> read_with_moves save ~number ~name:species);
    expectation;
  }

let hold_test (name, gap, expectation) =
  {
    Table_test.name = "hold_for " ^ name;
    input = (fun () -> hold_text (Pokedex_entry.hold_for ~gap));
    expectation;
  }

let number_test name species slug expectation =
  {
    Table_test.name;
    input =
      (fun () -> Option.fold ~none:"none" ~some:string_of_int (species slug));
    expectation;
  }

let numbered size at slug name =
  List.init size (fun i ->
      if i = at then (slug, name) else (string_of_int i, ""))

let number_tests =
  [
    number_test "number_of magikarp"
      (Pokedex_entry.number_of (numbered 160 128 "magikarp" "MAGIKARP"))
      "magikarp" "129";
    number_test "national_number_of raikou"
      (Pokedex_entry.national_number_of (numbered 386 242 "raikou" "RAIKOU"))
      "raikou" "243";
  ]

let () =
  Table_test.run "pokedex entry"
    (List.map entry_test entry_cases
    @ List.map move_test move_cases
    @ List.map hold_test hold_cases
    @ number_tests)

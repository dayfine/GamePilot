(* Living_dex_tour: fake_game_steps over MOVE POKéMON's box screen, its Pokémon
   menu and the summary, whose DOWN goes to the box's next Pokémon and does
   nothing on its last, as pret's SeekToNextMonInBox. *)

open OUnit2
open Matchers
open Frlg_actions
module C = Release_check
module T = Living_dex_tour

type screen = Box | Menu of int  (** The cursor's row. *) | Summary

type fake = {
  mutable screen : screen;
  mutable hand : Box_hand.spot;
  mutable cur_box : int;
  mutable closed : bool;
  mutable moved : bool;  (** MOVE was picked. *)
  mutable presses : int;
  mutable opened : int list;  (** Boxes a summary was opened in, last first. *)
  mutable pages : string list;  (** What each dwell saw, last first. *)
  drops : screen -> Wire.button -> int -> bool;
  menu : string list;
  board : (int * int, string) Hashtbl.t;
}

let slots = List.init 30 Fun.id

let make ?(drops = fun _ _ _ -> false) ?(menu = [ "MOVE"; "SUMMARY"; "CANCEL" ])
    boxed =
  let board = Hashtbl.create 32 in
  List.iter (fun (b, p, s) -> Hashtbl.replace board (b, p) s) boxed;
  {
    screen = Box;
    hand = Slot 0;
    cur_box = 6;
    closed = false;
    moved = false;
    presses = 0;
    opened = [];
    pages = [];
    drops;
    menu;
    board;
  }

let under st =
  match st.hand with
  | Slot p -> Hashtbl.find_opt st.board (st.cur_box, p)
  | Title | Button _ -> None

let move st (b : Wire.button) =
  match (st.hand, b) with
  | Title, (Left | Right) ->
      let d = if b = Left then -1 else 1 in
      st.cur_box <- ((st.cur_box - 1 + d + 14) mod 14) + 1
  | hand, b -> Option.iter (fun s -> st.hand <- s) (Box_hand.step hand b)

let next_in_box st =
  let later p s = s > p && Hashtbl.mem st.board (st.cur_box, s) in
  match st.hand with
  | Slot p ->
      Option.iter (fun s -> st.hand <- Slot s) (List.find_opt (later p) slots)
  | Title | Button _ -> ()

let pick st row =
  if List.nth st.menu row = "SUMMARY" then (
    st.opened <- st.cur_box :: st.opened;
    st.screen <- Summary)
  else (
    st.moved <- List.nth st.menu row = "MOVE";
    st.screen <- Box)

let act st (b : Wire.button) =
  match (st.screen, b) with
  | Box, A -> if under st <> None then st.screen <- Menu 0
  | Box, (Up | Down | Left | Right | Start) -> move st b
  | Menu row, Down -> st.screen <- Menu ((row + 1) mod List.length st.menu)
  | Menu row, A -> pick st row
  | Summary, Down -> next_in_box st
  | (Menu _ | Summary), B -> st.screen <- Box
  | _ -> ()

let press st b =
  let dropped = st.drops st.screen b st.presses in
  st.presses <- st.presses + 1;
  if not dropped then act st b

let read_grid st () =
  match (st.hand, st.screen) with
  | Title, Box ->
      Some (List.map (fun p -> Hashtbl.mem st.board (st.cur_box, p)) slots)
  | _ -> None

let label st row =
  match st.screen with Menu r when row r -> List.nth_opt st.menu r | _ -> None

let box_steps st : Box_to_party.game_steps =
  {
    move =
      {
        open_move_pokemon = (fun () -> st.hand <- Slot 0);
        press = press st;
        is_stars = (fun () -> st.hand = Title && st.cur_box = 1);
        title_box = (fun () -> None);
        wait_again = ignore;
        read_species =
          (fun () -> if st.screen = Summary then None else under st);
        read_menu_row0 =
          (fun () ->
            match st.screen with Menu _ -> List.nth_opt st.menu 0 | _ -> None);
        close = (fun () -> st.closed <- st.screen <> Summary);
      };
    read_grid = read_grid st;
    holds_item = (fun () -> Option.map (fun _ -> false) (under st));
  }

let fake_game_steps st : C.game_steps =
  {
    box = box_steps st;
    panel_occupied = (fun () -> Some (st.screen <> Summary && under st <> None));
    title_boxes = (fun () -> if st.hand = Title then [ st.cur_box ] else []);
    menu_label = (fun () -> label st (fun r -> r > 0));
    read_message = (fun _ -> None);
    read_answer = (fun () -> None);
    read_summary =
      (fun () ->
        match (st.screen, under st) with
        | Summary, Some s -> Some { C.species = Some s; shiny = s <> "ditto" }
        | _ -> None);
    wait = ignore;
  }

type outcome = {
  result : (int, string) result;
  pages : string list;  (** In the order shown. *)
  opened : int list;  (** The boxes, in the order opened. *)
  closed : bool;
}
[@@deriving show]

let run ?(boxes = [ 8; 9 ]) (st : fake) =
  let dwell () =
    st.pages <- Option.value (under st) ~default:"nothing" :: st.pages
  in
  let result =
    T.run ~log:ignore ~dwell (fake_game_steps st) boxes
    |> Result.map_error (fun (c : Pokemon_engine.Failure.cause) -> c.code)
  in
  {
    result;
    pages = List.rev st.pages;
    opened = List.rev st.opened;
    closed = st.closed;
  }

let is_outcome ?(pages = []) ?(opened = []) result =
  equal_to ~printer:show_outcome { result; pages; opened; closed = true }

let two_boxes =
  [
    (8, 0, "bulbasaur");
    (8, 1, "ivysaur");
    (8, 14, "ditto");
    (9, 3, "nidorina");
    (9, 29, "poliwag");
    (13, 0, "glitch");
  ]

let both = [ "bulbasaur"; "ivysaur"; "ditto"; "nidorina"; "poliwag" ]
let toured = is_outcome (Ok 5) ~pages:both ~opened:[ 8; 9 ]

(* The fake misses the first press of [button] on a summary. *)
let one_missed button =
  let missed = ref false in
  fun screen b _ ->
    let drop = screen = Summary && b = button && not !missed in
    if drop then missed := true;
    drop

let tour_tests =
  [
    ( "each box opened once, DOWN through it, gaps passed" >:: fun _ ->
      assert_that (run (make two_boxes)) toured );
    ( "an empty box passed by" >:: fun _ ->
      assert_that
        (run ~boxes:[ 7; 9 ] (make two_boxes))
        (is_outcome (Ok 2) ~pages:[ "nidorina"; "poliwag" ] ~opened:[ 9 ]) );
    ( "Unown's letters share a name: each is opened from the box" >:: fun _ ->
      let st = make [ (7, 5, "unown"); (7, 6, "unown"); (7, 7, "unown") ] in
      assert_that (run ~boxes:[ 7 ] st)
        (is_outcome (Ok 3)
           ~pages:[ "unown"; "unown"; "unown" ]
           ~opened:[ 7; 7; 7 ]) );
    ( "two of one species side by side both show" >:: fun _ ->
      let st = make [ (9, 2, "haunter"); (9, 3, "haunter"); (9, 5, "onix") ] in
      assert_that (run ~boxes:[ 9 ] st)
        (is_outcome (Ok 3)
           ~pages:[ "haunter"; "haunter"; "onix" ]
           ~opened:[ 9; 9 ]) );
    ( "a missed DOWN: the next is opened from the box" >:: fun _ ->
      assert_that
        (run (make ~drops:(one_missed Wire.Down) two_boxes))
        (is_outcome (Ok 5) ~pages:both ~opened:[ 8; 8; 9 ]) );
    ( "a missed B is pressed again" >:: fun _ ->
      assert_that (run (make ~drops:(one_missed Wire.B) two_boxes)) toured );
    ( "MOVE is never picked" >:: fun _ ->
      let st = make two_boxes in
      ignore (run st);
      assert_that st.moved (equal_to false) );
  ]

let stop_tests =
  [
    ( "B never answers: the summary stays" >:: fun _ ->
      let drops screen b _ = screen = Summary && b = Wire.B in
      let st = make ~drops [ (8, 0, "bulbasaur") ] in
      let outcome = run ~boxes:[ 8 ] st in
      assert_that outcome.result (equal_to (Error "tour_no_summary")) );
    ( "a menu with no SUMMARY" >:: fun _ ->
      assert_that
        (run (make ~menu:[ "MOVE"; "CANCEL" ] two_boxes))
        (is_outcome (Error "tour_no_summary")) );
  ]

let boxes_tests =
  [
    ( "the choices never reach the glitch or ACE boxes" >:: fun _ ->
      let all = List.concat_map T.boxes_of T.choices in
      assert_that
        (List.sort_uniq compare all)
        (equal_to [ 5; 6; 7; 8; 9; 10; 11; 12 ]) );
    ( "all starts at #1" >:: fun _ ->
      assert_that
        (T.boxes_of T.default_choice)
        (equal_to [ 8; 9; 10; 11; 12; 5; 6; 7 ]) );
  ]

let () =
  run_test_tt_main ("living_dex_tour" >::: tour_tests @ stop_tests @ boxes_tests)

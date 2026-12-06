(* Unit tests for Pokemon_home.Box_sync: ring-distance math, config validation,
   the full deposit -> save -> reopen -> return -> save -> close round-trip,
   console run 2026-12-05-01-dex-sync-testing-3's failure (a selection started
   on the dropped group's first Pokémon), run -5's (HOME's "?" warning after a
   drop), resuming a stopped sync, and the refusals. *)

open OUnit2
open Matchers
module S = Pokemon_home.Box_sync
module B = Pokemon_home.Box_view

let home_total = 300
let game_total = 32
let slots = B.columns * B.slot_rows

type box = string option array

(* In-memory stand-in for Pokémon HOME's box screen in Green Multi-Select mode:
   HOME's 300 boxes and the game's 32, slot by slot; the cursor's pane and
   slot; the held group, each Pokémon at its offset from the cursor. A drop
   leaves the cursor on the dropped group's first Pokémon, row by row (frame
   201 of that run: HOME 269's group in columns 1-2 left the cursor on
   column 1). [homes_cursor] false stands for a [cursor_to_first] that does
   nothing, the code before the fix. Dropping a Pokémon named in [warn_on]
   raises HOME's message box, which dims the boxes (no read passes) until A
   answers it, or never with [message_sticks]. Protocol breaks (a pane move
   off the screen, a drop onto a Pokémon, a press under the message box) are
   kept in [violations]. *)
type state = {
  home : box array;
  game : box array;
  mutable home_box : int;
  mutable game_box : int;
  mutable pane : B.pane;
  mutable row : int;
  mutable col : int;
  mutable holding : (int * int * string) list option;
  mutable multi_select : bool;
  mutable saves : int;
  mutable reopens : int;
  mutable closed : bool;
  mutable violations : string list;
  homes_cursor : bool;
  warn_on : string list;
  message_sticks : bool;
  mutable message : bool;
  mutable accepted : int;
  mutable logs : string list;
}

let make_state ?(homes_cursor = true) ?(warn_on = []) ?(message_sticks = false)
    () =
  {
    home = Array.init home_total (fun _ -> Array.make slots None);
    game = Array.init game_total (fun _ -> Array.make slots None);
    home_box = 1;
    game_box = 1;
    pane = Home_box;
    row = 0;
    col = 0;
    holding = None;
    multi_select = false;
    saves = 0;
    reopens = 0;
    closed = false;
    violations = [];
    homes_cursor;
    warn_on;
    message_sticks;
    message = false;
    accepted = 0;
    logs = [];
  }

let violate st v = st.violations <- v :: st.violations
let idx row col = (row * B.columns) + col
let name box row col = Printf.sprintf "%d:%d.%d" box row col

(* HOME [box] filled at [places] (row, col), each Pokémon named for its slot. *)
let fill st box places =
  List.iter
    (fun (row, col) ->
      st.home.(box - 1).(idx row col) <- Some (name box row col))
    places

let every_slot = List.init slots (fun i -> (i / B.columns, i mod B.columns))

let wrap n total =
  let r = (n - 1) mod total in
  (if r < 0 then r + total else r) + 1

let active st = function
  | B.Home_box -> st.home.(st.home_box - 1)
  | B.Game_box -> st.game.(st.game_box - 1)

let box_empty box = Array.for_all Option.is_none box

let pickup st =
  let box = active st st.pane in
  let held =
    List.filter_map
      (fun (row, col) ->
        match box.(idx row col) with
        | Some p when row >= st.row && col >= st.col ->
            box.(idx row col) <- None;
            Some (row - st.row, col - st.col, p)
        | Some _ | None -> None)
      every_slot
  in
  if st.holding <> None then violate st "picked up while holding";
  st.holding <- Some held

let place st box (dr, dc, p) =
  let row = st.row + dr and col = st.col + dc in
  if row >= B.slot_rows || col >= B.columns || box.(idx row col) <> None then
    violate st ("cannot drop " ^ p)
  else box.(idx row col) <- Some p

let drop st =
  match st.holding with
  | None -> violate st "dropped with nothing held"
  | Some held ->
      List.iter (place st (active st st.pane)) held;
      if List.exists (fun (_, _, p) -> List.mem p st.warn_on) held then
        st.message <- true;
      (match List.sort compare (List.map (fun (r, c, _) -> (r, c)) held) with
      | (dr, dc) :: _ ->
          st.row <- st.row + dr;
          st.col <- st.col + dc
      | [] -> ());
      st.holding <- None

let move_pane st ~from ~to_ =
  if st.message then violate st "moved under the message box"
  else if st.pane <> from then violate st "moved off the screen"
  else st.pane <- to_

let shift st dir n =
  let step = match dir with S.Prev_box -> -n | Next_box -> n in
  match st.pane with
  | Home_box -> st.home_box <- wrap (st.home_box + step) home_total
  | Game_box -> st.game_box <- wrap (st.game_box + step) game_total

let fill_of st pane =
  if box_empty (active st pane) then S.Empty else Holds_pokemon

let cursor_to_first st pane =
  if st.pane <> pane then Error "the cursor is on the other pane"
  else (
    if st.homes_cursor then (
      st.row <- 0;
      st.col <- 0);
    Ok ())

let expect st want pane msg =
  if (not st.message) && fill_of st pane = want then Ok () else Error msg

let dismiss_message st () =
  if st.message_sticks then false
  else (
    st.message <- false;
    st.accepted <- st.accepted + 1;
    true)

(* Box_sync.game_steps backed by [state]. *)
let fake_game_steps st : S.game_steps =
  {
    ensure_multi_select =
      (fun () ->
        st.multi_select <- true;
        Ok ());
    goto_home_box =
      (fun target ->
        st.home_box <- target;
        Ok ());
    expect_home_box =
      (fun target ->
        if st.home_box = target then Ok ()
        else Error (Printf.sprintf "expected HOME %d got %d" target st.home_box));
    expect_pane_empty = expect st Empty;
    expect_pane_occupied = expect st Holds_pokemon;
    read_pane = (fun pane -> Ok (fill_of st pane));
    cursor_to_first = cursor_to_first st;
    move_cursor_right_pane =
      (fun () -> move_pane st ~from:Home_box ~to_:Game_box);
    move_cursor_left_pane =
      (fun () -> move_pane st ~from:Game_box ~to_:Home_box);
    shift_box = shift st;
    pickup_full_box = (fun () -> pickup st);
    drop_box = (fun () -> drop st);
    await_message = (fun () -> st.message);
    dismiss_message = dismiss_message st;
    save =
      (fun () ->
        st.saves <- st.saves + 1;
        Ok ());
    reopen_game =
      (fun () ->
        st.reopens <- st.reopens + 1;
        st.game_box <- 1;
        st.pane <- Home_box;
        st.row <- 0;
        st.col <- 0;
        Ok ());
    close =
      (fun () ->
        st.closed <- true;
        Ok ());
    log = (fun line -> st.logs <- line :: st.logs);
  }

(* The run's boxes: HOME 261..267 full; 268 with column 0's rows 1, 2, 4 and 5
   and 11 more; 269 with two Pokémon, in columns 2 and 3 of row 1. *)
let home_268 =
  [ (0, 0); (1, 0); (3, 0); (4, 0); (0, 3); (1, 1); (1, 2) ]
  @ [ (2, 3); (2, 4); (2, 5); (3, 3); (3, 4); (3, 5); (4, 3); (4, 4) ]

let run_cfg : S.config = { home_start = 261; box_count = 9; game_boxes = 32 }

let run_boxes st =
  for b = 261 to 267 do
    fill st b every_slot
  done;
  fill st 268 home_268;
  fill st 269 [ (0, 1); (0, 2) ]

let copy st = Array.map Array.copy st.home

let game_box_of (cfg : S.config) home_box =
  cfg.game_boxes - (home_box - cfg.home_start)

(* The saved state after every deposit: HOME's boxes in the game's. *)
let deposited st (cfg : S.config) home_box =
  let h = st.home.(home_box - 1) in
  st.game.(game_box_of cfg home_box - 1) <- Array.copy h;
  Array.fill h 0 slots None

let range (cfg : S.config) =
  List.init cfg.box_count (fun i -> cfg.home_start + i)

let home_boxes st (cfg : S.config) =
  List.map (fun b -> st.home.(b - 1)) (range cfg)

let game_boxes st (cfg : S.config) =
  List.map (fun b -> st.game.(game_box_of cfg b - 1)) (range cfg)

let restored before st cfg =
  all_of
    [
      field
        (fun () -> home_boxes st cfg)
        (elements_are (List.map (fun b -> equal_to before.(b - 1)) (range cfg)));
      field
        (fun () -> List.map box_empty (game_boxes st cfg))
        (each (equal_to true));
      field (fun () -> st.violations) is_empty;
      field (fun () -> st.closed) (equal_to true);
    ]
    ()

let test_shortest_delta _ =
  assert_that
    (List.map
       (fun (current, target) -> S.shortest_delta ~current ~target)
       [ (1, 241); (241, 1); (241, 250); (250, 241); (150, 150) ])
    (elements_are (List.map equal_to [ -60; 60; 9; -9; 0 ]))

let test_validate_config _ =
  assert_that
    (List.map S.validate_config
       [
         { home_start = 241; box_count = 10; game_boxes = 32 };
         { home_start = 0; box_count = 10; game_boxes = 32 };
         { home_start = 295; box_count = 10; game_boxes = 32 };
         { home_start = 1; box_count = 33; game_boxes = 32 };
       ])
    (elements_are [ is_ok; is_error; is_error; is_error ])

let test_full_sync _ =
  let st = make_state () in
  run_boxes st;
  let before = copy st in
  assert_that (S.run_sync (fake_game_steps st) run_cfg) is_ok;
  restored before st run_cfg;
  assert_that st.multi_select (equal_to true);
  assert_that (st.saves, st.reopens) (pair (equal_to 2) (equal_to 1))

let test_run_failure_without_homing _ =
  let st = make_state ~homes_cursor:false () in
  run_boxes st;
  assert_that
    (S.run_sync (fake_game_steps st) run_cfg)
    (is_error_and_holds
       (contains_substring "game box 25 did not empty after return"));
  assert_that
    (Array.to_list st.game.(25 - 1))
    (equal_to
       (List.map
          (fun place ->
            if List.mem place [ (0, 0); (1, 0); (3, 0); (4, 0) ] then
              Some (name 268 (fst place) (snd place))
            else None)
          every_slot));
  assert_that
    (List.filter_map Fun.id (Array.to_list st.home.(268 - 1)))
    (size_is 11);
  assert_that st.saves (equal_to 1)

(* Run -5: HOME 284's group held a "?" Drowzee; here HOME 268's row 2 column
   1, dropped on deposit and again on return. *)
let question_mark = name 268 1 0

let test_warning_accepted _ =
  let st = make_state ~warn_on:[ question_mark ] () in
  run_boxes st;
  let before = copy st in
  assert_that (S.run_sync (fake_game_steps st) run_cfg) is_ok;
  restored before st run_cfg;
  assert_that st.accepted (equal_to 2 ~printer:string_of_int);
  assert_that
    (List.filter (String.starts_with ~prefix:"HOME warns") (List.rev st.logs))
    (elements_are
       [
         equal_to ~printer:Fun.id
           "HOME warns that '?' Pokémon will reach fewer games after saving \
            (the deposit of HOME 268 into game box 25); accepted.";
         equal_to ~printer:Fun.id
           "HOME warns that '?' Pokémon will reach fewer games after saving \
            (the return of game box 25 into HOME 268); accepted.";
       ])

let test_warning_stays _ =
  let st = make_state ~warn_on:[ question_mark ] ~message_sticks:true () in
  run_boxes st;
  assert_that
    (S.run_sync (fake_game_steps st) run_cfg)
    (is_error_and_holds
       (equal_to ~printer:Fun.id
          "HOME's message box stayed after 3 presses of A (the deposit of HOME \
           268 into game box 25); Pokémon HOME left open, unsaved"));
  assert_that (st.saves, st.violations)
    (pair (equal_to ~printer:string_of_int 0) is_empty)

let test_resume_after_deposits _ =
  let st = make_state () in
  run_boxes st;
  let before = copy st in
  List.iter (deposited st run_cfg) (range run_cfg);
  assert_that (S.run_sync (fake_game_steps st) run_cfg) is_ok;
  restored before st run_cfg;
  assert_that (st.saves, st.reopens) (pair (equal_to 1) (equal_to 0))

let test_resume_after_some_deposits _ =
  let st = make_state () in
  run_boxes st;
  let before = copy st in
  List.iter (deposited st run_cfg) [ 261; 262; 263 ];
  assert_that (S.run_sync (fake_game_steps st) run_cfg) is_ok;
  restored before st run_cfg;
  assert_that (st.saves, st.reopens) (pair (equal_to 2) (equal_to 1))

let test_half_returned_box _ =
  let st = make_state () in
  run_boxes st;
  List.iter (deposited st run_cfg) (range run_cfg);
  st.home.(269 - 1).(idx 0 1) <- st.game.(24 - 1).(idx 0 1);
  st.game.(24 - 1).(idx 0 1) <- None;
  let home_before = copy st and game_before = Array.map Array.copy st.game in
  assert_that
    (S.run_sync (fake_game_steps st) run_cfg)
    (is_error_and_holds
       (contains_substring
          "game box 24 is not empty before deposit and HOME box 269 holds"));
  assert_that
    (st.home, st.game, st.saves)
    (all_of
       [
         (fun (h, _, _) -> assert_that h (equal_to home_before));
         (fun (_, g, _) -> assert_that g (equal_to game_before));
         (fun (_, _, saves) -> assert_that saves (equal_to 0));
       ])

let test_both_empty _ =
  let st = make_state () in
  run_boxes st;
  st.home.(265 - 1) <- Array.make slots None;
  assert_that
    (S.run_sync (fake_game_steps st) run_cfg)
    (is_error_and_holds
       (contains_substring "HOME box 265 and game box 28 are both empty"));
  assert_that st.saves (equal_to 0)

let test_refuses_non_empty_game_box _ =
  let st = make_state () in
  run_boxes st;
  st.game.(30 - 1).(idx 2 2) <- Some "existing";
  assert_that
    (S.run_sync (fake_game_steps st) run_cfg)
    (is_error_and_holds (contains_substring "game box 30 is not empty"));
  assert_that
    (st.saves, st.game.(30 - 1).(idx 2 2))
    (pair (equal_to 0) (is_some_and (equal_to "existing")))

let () =
  run_test_tt_main
    ("box_sync"
    >::: [
           "shortest delta" >:: test_shortest_delta;
           "validate config" >:: test_validate_config;
           "full sync" >:: test_full_sync;
           "the run's failure: no homing before a selection"
           >:: test_run_failure_without_homing;
           "run -5: the '?' warning accepted" >:: test_warning_accepted;
           "the '?' warning stays: an error, unsaved" >:: test_warning_stays;
           "resume after every deposit" >:: test_resume_after_deposits;
           "resume after some deposits" >:: test_resume_after_some_deposits;
           "a half-returned box" >:: test_half_returned_box;
           "a pair both empty" >:: test_both_empty;
           "refuses a non-empty game box" >:: test_refuses_non_empty_game_box;
         ])

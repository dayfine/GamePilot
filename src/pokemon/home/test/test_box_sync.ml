(* Unit tests for Pokemon_home.Box_sync: ring-distance math, config validation,
   the full deposit -> save -> reopen -> return -> save -> close round-trip and
   its presses, boxes with Pokémon marked as unable to enter the game
   (Partial_box: they stay in HOME), console run 2026-12-05-01-dex-sync-testing-3's boxes (a drop
   that leaves the cursor off row 0 column 0), run -5's (HOME's "?" warning
   after a drop), resuming a stopped sync, the refusals, several ranges
   in one HOME session, boxes kept in the game (keep_in_game: no return), and
   what a run reports of each box it deposited (its observations), read back
   from the log lines into a slot audit. *)

open OUnit2
open Matchers
module S = Pokemon_home.Box_sync
module B = Pokemon_home.Box_view
module R = Pokemon_home.Cursor_route
module P = Pokemon_home.Partial_box

let home_total = 300
let game_total = 32
let slots = B.columns * B.slot_rows

type box = string option array

(* In-memory stand-in for Pokémon HOME's box screen in Green Multi-Select mode:
   HOME's 300 boxes and the game's 32, slot by slot; the cursor's pane and
   slot, its columns a ring of 12 (HOME's 0-5, the game's 0-5); the held
   group, each Pokémon at its offset from the selection's top left, where the
   cursor goes once it is held. A selection is the rectangle between its two
   A presses. A drop leaves the cursor on the dropped group's first Pokémon,
   row by row (frame 201 of that run: HOME 269's group in columns 1-2 left the
   cursor on column 1). Every press is counted, and each walk's route kept;
   [walks] false loses a walk's presses. Dropping a group with a Pokémon named
   in [warn_on] raises HOME's message box, which dims the boxes (no read
   passes) until A answers it, or never with [message_sticks]; as on the
   console (run 2026-12-10-01-dex-sync-testing-2), the group stays held, and
   the next A drops it, or warns again for the first [warnings] drops. A
   group with a Pokémon named in [refuse_on] raises HOME's refusal in the
   message box instead, the group still held after the A that answers it; B
   then puts it back in its slots (the first [cancels] Bs only: later ones do
   nothing), the cursor left where it was. With nothing held, the name
   tooltip of the Pokémon under the cursor covers the slot above it, which
   then reads as a Pokémon (that run's box 65, frame 117: game slot 13 over
   the cursor on slot 19). A Pokémon named in [marked]
   shows HOME's no-entry mark; [marks_after_save] replaces them at the first
   save, as a reader that reads them differently on the return. Protocol
   breaks (a pane move off the screen, a drop onto a Pokémon, a press under
   the message box, a marked Pokémon picked up from HOME's box, B with nothing
   held, which leaves the boxes) are kept in [violations]. *)
type state = {
  home : box array;
  game : box array;
  mutable home_box : int;
  mutable game_box : int;
  mutable pane : B.pane;
  mutable row : int;
  mutable col : int;
  mutable holding : (int * int * string) list option;
  mutable origin : (box * int * int) option;
  mutable cancels : int;
  mutable multi_select : bool;
  mutable saves : int;
  mutable reopens : int;
  mutable closed : bool;
  mutable violations : string list;
  walks : bool;
  mutable presses : int;
  mutable routes : Wire.button list list;
  warn_on : string list;
  refuse_on : string list;
  mutable refused : bool;
  warnings : int;
  mutable warned : int;
  message_sticks : bool;
  mutable message : bool;
  mutable accepted : int;
  mutable logs : string list;
  mutable marked : string list;
  marks_after_save : string list option;
  mutable selections : int;
}

let make_state ?(walks = true) ?(warn_on = []) ?(refuse_on = []) ?(warnings = 1)
    ?(message_sticks = false) ?(marked = []) ?marks_after_save
    ?(cancels = max_int) () =
  {
    origin = None;
    cancels;
    refuse_on;
    refused = false;
    warnings;
    warned = 0;
    marked;
    marks_after_save;
    selections = 0;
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
    walks;
    presses = 0;
    routes = [];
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
let ring = 2 * B.columns

let ring_step st delta =
  let place =
    (match st.pane with Home_box -> 0 | Game_box -> B.columns) + st.col
  in
  let p = (((place + delta) mod ring) + ring) mod ring in
  st.pane <- (if p < B.columns then Home_box else Game_box);
  st.col <- p mod B.columns

let row_step st delta =
  let row = st.row + delta in
  if row < 0 || row >= B.slot_rows then violate st "moved off the rows"
  else st.row <- row

let move st (button : Wire.button) =
  if st.message then violate st "moved under the message box"
  else
    match button with
    | Left -> ring_step st (-1)
    | Right -> ring_step st 1
    | Up -> row_step st (-1)
    | Down -> row_step st 1
    | _ -> violate st "not a D-pad press"

let walk st route =
  st.presses <- st.presses + List.length route;
  st.routes <- route :: st.routes;
  if st.walks then List.iter (move st) route

(* Inside the box during a selection: a press off its edge is a break. *)
let select_move st (button : Wire.button) =
  let col =
    match button with Left -> st.col - 1 | Right -> st.col + 1 | _ -> st.col
  in
  let row = match button with Down -> st.row + 1 | _ -> st.row in
  if col < 0 || col >= B.columns || row >= B.slot_rows then
    violate st "selection left the box"
  else (
    st.row <- row;
    st.col <- col)

let select_presses st presses =
  st.selections <- st.selections + 1;
  st.presses <- st.presses + List.length presses;
  let r0 = st.row and c0 = st.col in
  List.iter (select_move st) (List.filter (fun b -> b <> Wire.A) presses);
  let top = min r0 st.row and bottom = max r0 st.row in
  let left = min c0 st.col and right = max c0 st.col in
  let box = active st st.pane in
  let held =
    List.filter_map
      (fun (row, col) ->
        match box.(idx row col) with
        | Some p when row >= top && row <= bottom && col >= left && col <= right
          ->
            box.(idx row col) <- None;
            Some (row - top, col - left, p)
        | Some _ | None -> None)
      every_slot
  in
  if st.holding <> None then violate st "picked up while holding";
  if
    st.pane = Home_box
    && List.exists (fun (_, _, p) -> List.mem p st.marked) held
  then violate st "picked up a marked Pokémon";
  st.holding <- Some held;
  st.origin <- Some (box, top, left);
  st.warned <- 0;
  st.row <- top;
  st.col <- left

let select st corner = select_presses st (R.selection corner)

let place st box (dr, dc, p) =
  let row = st.row + dr and col = st.col + dc in
  if row >= B.slot_rows || col >= B.columns || box.(idx row col) <> None then
    violate st ("cannot drop " ^ p)
  else box.(idx row col) <- Some p

let warns st held =
  st.warned < st.warnings
  && List.exists (fun (_, _, p) -> List.mem p st.warn_on) held

let drop st =
  st.presses <- st.presses + 1;
  match st.holding with
  | _ when st.message -> violate st "dropped under the message box"
  | None -> violate st "dropped with nothing held"
  | Some held when List.exists (fun (_, _, p) -> List.mem p st.refuse_on) held
    ->
      st.refused <- true;
      st.message <- true
  | Some held when warns st held ->
      st.warned <- st.warned + 1;
      st.message <- true
  | Some held ->
      List.iter (place st (active st st.pane)) held;
      (match List.sort compare (List.map (fun (r, c, _) -> (r, c)) held) with
      | (dr, dc) :: _ ->
          st.row <- st.row + dr;
          st.col <- st.col + dc
      | [] -> ());
      st.holding <- None

(* Carrying: 6 presses round the ring, from [from] to the other box. *)
let carry st ~from (button : Wire.button) =
  if st.pane <> from then violate st "carried from the other box"
  else (
    st.presses <- st.presses + B.columns;
    List.iter (move st) (List.init B.columns (fun _ -> button)))

let shift st dir n =
  st.presses <- st.presses + n;
  let step = match dir with S.Prev_box -> -n | Next_box -> n in
  match st.pane with
  | Home_box -> st.home_box <- wrap (st.home_box + step) home_total
  | Game_box -> st.game_box <- wrap (st.game_box + step) game_total

let fill_of st pane =
  if box_empty (active st pane) then S.Empty else Holds_pokemon

let find_cursor st pane : (B.slot, string) result =
  if st.pane <> pane then Error "the cursor is on the other pane"
  else Ok { pane; row = st.row; col = st.col }

let expect_cursor st (slot : B.slot) =
  if st.pane = slot.pane && st.row = slot.row && st.col = slot.col then Ok ()
  else Error ("the cursor did not reach " ^ B.slot_to_string slot)

let expect st want pane msg =
  if (not st.message) && st.holding = None && fill_of st pane = want then Ok ()
  else Error msg

(* What a drop's wait sees: the message box (a refusal or not), the group
   landed, or neither. *)
let await_drop st : Pokemon_home.Home_message.drop =
  if st.message then if st.refused then Refused else Warning
  else if st.holding = None then Landed
  else Not_landed

let dismiss_message st () =
  st.presses <- st.presses + 1;
  if st.message_sticks then false
  else (
    st.message <- false;
    st.refused <- false;
    st.accepted <- st.accepted + 1;
    true)

(* B: the held group back where it was picked up, the cursor unmoved. *)
let cancel_hold st () =
  st.presses <- st.presses + 1;
  match (st.holding, st.origin) with
  | _ when st.message -> violate st "pressed B under the message box"
  | None, _ | _, None -> violate st "pressed B with nothing held"
  | Some _, Some _ when st.cancels <= 0 -> ()
  | Some held, Some (box, top, left) ->
      st.cancels <- st.cancels - 1;
      List.iter
        (fun (dr, dc, p) -> box.(idx (top + dr) (left + dc)) <- Some p)
        held;
      st.holding <- None

let slot_at st (s : B.slot) = (active st s.pane).(idx s.row s.col)

let slots_where st pane test =
  Ok (List.filter (fun s -> test (slot_at st s)) (B.all_slots pane))

let cursor_slot st : B.slot = { pane = st.pane; row = st.row; col = st.col }

let under_tooltip st (s : B.slot) =
  st.holding = None && (not st.message) && s.pane = st.pane
  && s.row = st.row - 1
  && s.col = st.col
  && slot_at st (cursor_slot st) <> None

(* The pane's slots that read as holding a Pokémon, the tooltip's too. *)
let reads_occupied st pane =
  Ok
    (List.filter
       (fun s -> slot_at st s <> None || under_tooltip st s)
       (B.all_slots pane))

let is_marked st = function Some p -> List.mem p st.marked | None -> false

let select_area st (a : P.area) =
  if st.row <> a.top || st.col <> a.left then
    violate st "selected off its corner";
  select_presses st (P.selection a)

let moved st ~from ~into =
  (not st.message) && st.holding = None
  && List.for_all (fun s -> slot_at st s = None) from
  && List.for_all (fun s -> slot_at st s <> None) into

(* Partial_box.game_steps backed by [state]. *)
let fake_partial_steps st : P.game_steps =
  {
    read_marks = (fun () -> slots_where st Home_box (is_marked st));
    read_occupied = reads_occupied st;
    find_cursor = find_cursor st;
    walk = walk st;
    expect_cursor = expect_cursor st;
    select_area = select_area st;
    carry =
      (function
      | Home_box -> carry st ~from:Home_box Right
      | Game_box -> carry st ~from:Game_box Left);
    drop = (fun () -> drop st);
    await_drop = (fun ~from:_ ~into:_ -> await_drop st);
    dismiss_message = dismiss_message st;
    cancel_hold = cancel_hold st;
    expect_moved =
      (fun ~from ~into msg -> if moved st ~from ~into then Ok () else Error msg);
    log = (fun line -> st.logs <- line :: st.logs);
  }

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
    find_cursor = find_cursor st;
    walk = walk st;
    expect_cursor = expect_cursor st;
    move_cursor_right_pane = (fun () -> carry st ~from:Home_box Right);
    move_cursor_left_pane = (fun () -> carry st ~from:Game_box Left);
    shift_box = shift st;
    select_full_box = select st;
    drop_box = (fun () -> drop st);
    await_drop = (fun _ -> await_drop st);
    dismiss_message = dismiss_message st;
    save =
      (fun () ->
        st.saves <- st.saves + 1;
        Option.iter (fun m -> st.marked <- m) st.marks_after_save;
        Ok ());
    reopen_game =
      (fun () ->
        if st.closed then violate st "reopen after HOME closed";
        st.reopens <- st.reopens + 1;
        st.game_box <- 1;
        st.pane <- Home_box;
        st.row <- 0;
        st.col <- 0;
        Ok ());
    close =
      (fun () ->
        if st.closed then violate st "HOME closed twice";
        st.closed <- true;
        Ok ());
    partial = fake_partial_steps st;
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

let show_route r = String.concat " " (List.map Wire.string_of_button r)

let route_printer routes =
  String.concat "; " (List.map (fun r -> "[" ^ show_route r ^ "]") routes)

(* Two full boxes, HOME 1 and 2 into game boxes 32 and 31. Each deposit: L
   (the game's box, the cursor on it), Left once to HOME's row 0 column 5, R
   (none for the first), the selection (11), Right 6 times, A: 21, and Right 6
   times first to reach the game's box. Reopened, Right 6 times and L twice;
   the first return selects where the cursor is (18), the second pages HOME's
   box, walks Left once to the game's row 0 column 5 and pages that (21). The
   code before walked Left or Right 6 times plus the way back to row 0 column
   0 between the panes instead: 109 presses. *)
let test_presses _ =
  let st = make_state () in
  fill st 1 every_slot;
  fill st 2 every_slot;
  let cfg : S.config = { home_start = 1; box_count = 2; game_boxes = 32 } in
  let before = copy st in
  assert_that (S.run_sync (fake_game_steps st) cfg) is_ok;
  restored before st cfg;
  assert_that st.presses (equal_to ~printer:string_of_int 94);
  assert_that (List.rev st.routes)
    (equal_to ~printer:route_printer [ [ Left ]; [ Left ]; []; [ Left ] ])

(* The run's boxes: HOME 269's two Pokémon in row 0's columns 1 and 2 leave
   the cursor on HOME's column 1 after their return; the walk to the game's
   box then takes Left twice, to its row 0 column 5. *)
let test_run_boxes_routes _ =
  let st = make_state () in
  run_boxes st;
  assert_that (S.run_sync (fake_game_steps st) run_cfg) is_ok;
  let lefts = List.init 7 (fun _ -> [ Wire.Left ]) in
  assert_that (List.rev st.routes)
    (equal_to ~printer:route_printer
       (List.init 9 (fun _ -> [ Wire.Left ])
       @ [ []; [ Wire.Left; Left ] ]
       @ lefts))

(* HOME 100's first Pokémon in row 2 column 3: after its deposit the cursor is
   on the game's row 2 column 3, and the nearer corner of HOME's box is row 0
   column 0, Up twice and Right 3 times round the ring. *)
let test_cursor_off_corner _ =
  let st = make_state () in
  fill st 100 [ (2, 3); (2, 4); (4, 5) ];
  fill st 101 every_slot;
  let cfg : S.config = { home_start = 100; box_count = 2; game_boxes = 32 } in
  let before = copy st in
  assert_that (S.run_sync (fake_game_steps st) cfg) is_ok;
  restored before st cfg;
  assert_that
    (List.nth (List.rev st.routes) 1)
    (equal_to ~printer:show_route [ Up; Up; Right; Right; Right ])

let test_walk_lost _ =
  let st = make_state ~walks:false () in
  run_boxes st;
  let before = copy st in
  assert_that
    (S.run_sync (fake_game_steps st) run_cfg)
    (is_error_and_holds
       (equal_to ~printer:Fun.id
          "the cursor did not reach HOME's box row 1 column 6"));
  assert_that
    (st.home, st.saves, st.holding)
    (all_of
       [
         (fun (h, _, _) -> assert_that h (equal_to before));
         (fun (_, saves, _) -> assert_that saves (equal_to 0));
         (fun (_, _, holding) -> assert_that holding is_none);
       ])

(* Run -5: HOME 284's group held a "?" Drowzee; here HOME 268's row 2 column
   1, dropped on deposit and again on return. As in run
   2026-12-10-01-dex-sync-testing-2, each warning shows at the drop and the
   group lands at the A after the one that answers it. *)
let question_mark = name 268 1 0

let warned_and_dropped st ~deposit ~return =
  let lines what =
    [
      "HOME warns that '?' Pokémon will reach fewer games after saving (" ^ what
      ^ "); accepted.";
      "The group is still held after the warning (" ^ what
      ^ "); A to drop it again (2/3).";
    ]
  in
  assert_that st.accepted (equal_to 2 ~printer:string_of_int);
  assert_that
    (List.filter
       (fun l ->
         String.starts_with ~prefix:"HOME warns" l
         || String.starts_with ~prefix:"The group is still held" l)
       (List.rev st.logs))
    (elements_are
       (List.map (equal_to ~printer:Fun.id) (lines deposit @ lines return)))

let test_warning_accepted _ =
  let st = make_state ~warn_on:[ question_mark ] () in
  run_boxes st;
  let before = copy st in
  assert_that (S.run_sync (fake_game_steps st) run_cfg) is_ok;
  restored before st run_cfg;
  warned_and_dropped st ~deposit:"the deposit of HOME 268 into game box 25"
    ~return:"the return of game box 25 into HOME 268"

(* A warning at every drop: the group still held after the third, the deposit
   stops unsaved at the check that HOME's box emptied. *)
let test_warning_every_drop _ =
  let st = make_state ~warn_on:[ question_mark ] ~warnings:3 () in
  run_boxes st;
  assert_that
    (S.run_sync (fake_game_steps st) run_cfg)
    (is_error_and_holds
       (equal_to ~printer:Fun.id "HOME box 268 did not empty after deposit"));
  assert_that
    (st.accepted, st.saves, st.violations)
    (all_of
       [
         (fun (n, _, _) -> assert_that n (equal_to ~printer:string_of_int 3));
         (fun (_, saves, _) -> assert_that saves (equal_to 0));
         (fun (_, _, v) -> assert_that v is_empty);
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

(* Boxes with marked Pokémon: the living dex's odd boxes, one a run, each
   slot numbered 1 to 30 row by row as the user counts them. *)
let one_box home_start : S.config =
  { home_start; box_count = 1; game_boxes = 32 }

let slot_name box n = name box ((n - 1) / B.columns) ((n - 1) mod B.columns)

let logged st prefix =
  List.filter (String.starts_with ~prefix) (List.rev st.logs)

let clean st =
  assert_that
    (st.violations, st.holding, st.closed)
    (all_of
       [
         (fun (v, _, _) -> assert_that v is_empty);
         (fun (_, h, _) -> assert_that h is_none);
         (fun (_, _, c) -> assert_that c (equal_to true));
       ])

(* Box 61: slot 23 (902-905's neighbour, blocked for SV) stays; the rest go as
   rows 1-3, row 4's columns 1-4 and 6, and row 5: 4 groups each way. *)
let test_mixed_box _ =
  let st = make_state ~marked:[ slot_name 61 23 ] () in
  fill st 61 every_slot;
  let before = copy st in
  assert_that (S.run_sync (fake_game_steps st) (one_box 61)) is_ok;
  restored before st (one_box 61);
  clean st;
  assert_that st.selections (equal_to ~printer:string_of_int 8);
  assert_that (logged st "HOME box 61")
    (elements_are
       [
         equal_to ~printer:Fun.id
           "HOME box 61: slots 23 show the no-entry mark and stay; the other \
            29 Pokémon go to game box 32 in 4 groups.";
       ])

(* Box 63's five (slots 1, 7, 21, 22, 30): rows 1-2's columns 2-6, row 3, row
   4's columns 1-2 and 5-6, row 5's columns 1-5: 5 groups each way. *)
let box_63_marks = [ 1; 7; 21; 22; 30 ]

let test_five_marks _ =
  let st = make_state ~marked:(List.map (slot_name 63) box_63_marks) () in
  fill st 63 every_slot;
  let before = copy st in
  assert_that (S.run_sync (fake_game_steps st) (one_box 63)) is_ok;
  restored before st (one_box 63);
  clean st;
  assert_that st.selections (equal_to ~printer:string_of_int 10);
  assert_that st.saves (equal_to 2)

(* Box 65 of run 2026-12-10-01-dex-sync-testing-2: slots 7, 9-13, 17 and 18
   marked, slot 30 empty. The last group, rows 4-5, drops with the cursor on
   slot 19, under the game's empty slot 13; the check reads from row 1. *)
let box_65_marks = [ 7; 9; 10; 11; 12; 13; 17; 18 ]

let test_last_group_under_empty_slot _ =
  let st = make_state ~marked:(List.map (slot_name 65) box_65_marks) () in
  fill st 65 (List.filter (fun p -> p <> (4, 5)) every_slot);
  let before = copy st in
  assert_that (S.run_sync (fake_game_steps st) (one_box 65)) is_ok;
  restored before st (one_box 65);
  clean st;
  assert_that st.selections (equal_to ~printer:string_of_int 8)

(* No mark: the whole-box path, one selection each way. *)
let test_no_marks _ =
  let st = make_state () in
  fill st 65 every_slot;
  let before = copy st in
  assert_that (S.run_sync (fake_game_steps st) (one_box 65)) is_ok;
  restored before st (one_box 65);
  assert_that st.selections (equal_to ~printer:string_of_int 2);
  assert_that (logged st "HOME box 65") is_empty

let test_all_marked _ =
  let st =
    make_state ~marked:(List.init slots (fun i -> slot_name 61 (i + 1))) ()
  in
  fill st 61 every_slot;
  let before = copy st in
  assert_that
    (S.run_sync (fake_game_steps st) (one_box 61))
    (is_error_and_holds
       (equal_to ~printer:Fun.id
          "every Pokémon in HOME box 61 shows the no-entry mark: nothing to \
           move; Pokémon HOME left open, unsaved"));
  assert_that st.home (equal_to before);
  assert_that
    (st.selections, st.saves, st.violations)
    (all_of
       [
         (fun (n, _, _) -> assert_that n (equal_to 0));
         (fun (_, saves, _) -> assert_that saves (equal_to 0));
         (fun (_, _, v) -> assert_that v is_empty);
       ])

(* Box 61 with slot 23 marked and a "?" Pokémon in slot 1: the warning shows
   at the drop of rows 1-3 each way, and the group lands at the next A. *)
let test_partial_warning_accepted _ =
  let st =
    make_state ~marked:[ slot_name 61 23 ] ~warn_on:[ slot_name 61 1 ] ()
  in
  fill st 61 every_slot;
  let before = copy st in
  assert_that (S.run_sync (fake_game_steps st) (one_box 61)) is_ok;
  restored before st (one_box 61);
  clean st;
  warned_and_dropped st ~deposit:"the deposit of HOME 61 into game box 32"
    ~return:"the return of game box 32 into HOME 61"

(* Run 2026-12-10-01-dex-sync-testing-1: HOME refuses the group (a shield
   Pokémon the marks do not show); here HOME 268's whole box, on the
   whole-box path. A answers the refusal, B puts the box back, and its
   Pokémon go one at a time: HOME refuses row 2 column 1 alone too, which
   stays in HOME 268 through the save; the return goes round it and every box
   is restored. *)
let test_refusal _ =
  let st = make_state ~refuse_on:[ question_mark ] () in
  run_boxes st;
  let before = copy st in
  assert_that (S.run_sync (fake_game_steps st) run_cfg) is_ok;
  restored before st run_cfg;
  clean st;
  assert_that (st.saves, st.accepted) (pair (equal_to 2) (equal_to 2));
  assert_that (logged st "HOME refuses")
    (elements_are
       (List.map (equal_to ~printer:Fun.id)
          [
            "HOME refuses HOME box 268's whole box in game box 25: put back; \
             moving its Pokémon one at a time.";
            "HOME refuses slot 7 alone (the deposit of HOME 268 into game box \
             25): put back; it stays, as a marked Pokémon does.";
          ]));
  assert_that (logged st "HOME box 268")
    (elements_are
       [
         equal_to ~printer:Fun.id
           "HOME box 268: HOME refused slots 7; they stay, as marked Pokémon \
            do.";
         equal_to ~printer:Fun.id
           "HOME box 268's no-entry marks now read on slots none; returning \
            around slots 7, the Pokémon that stayed (marked or refused).";
       ])

(* Box 67 of run 2026-12-10-01-dex-sync-testing-4: slots 6, 7 and 9 marked,
   and HOME refuses the Tyranitar in slot 5, which shows a green badge the
   marks do not read. The group of row 1's slots 1-5 is refused, put back and
   moved one at a time: slots 1-4 land, slot 5 is refused alone and stays.
   The other groups go as before; the checks and the return count slot 5
   with the marked ones. *)
let box_67_marks = [ 6; 7; 9 ]

let test_partial_refusal _ =
  let st =
    make_state
      ~marked:(List.map (slot_name 67) box_67_marks)
      ~refuse_on:[ slot_name 67 5 ]
      ()
  in
  fill st 67 every_slot;
  let before = copy st in
  assert_that (S.run_sync (fake_game_steps st) (one_box 67)) is_ok;
  restored before st (one_box 67);
  clean st;
  assert_that (logged st "HOME refuses")
    (elements_are
       (List.map (equal_to ~printer:Fun.id)
          [
            "HOME refuses the group of slots 1, 2, 3, 4, 5 (the deposit of \
             HOME 67 into game box 32): put back; moving them one at a time.";
            "HOME refuses slot 5 alone (the deposit of HOME 67 into game box \
             32): put back; it stays, as a marked Pokémon does.";
          ]));
  assert_that
    (logged st "HOME box 67: HOME refused")
    (elements_are
       [
         equal_to ~printer:Fun.id
           "HOME box 67: HOME refused slots 5; they stay, as marked Pokémon do.";
       ])

(* The same box, B putting back only the refused group: slot 5 refused alone
   stays held over the game's box, and the deposit stops unsaved. *)
let test_single_not_put_back _ =
  let st =
    make_state
      ~marked:(List.map (slot_name 67) box_67_marks)
      ~refuse_on:[ slot_name 67 5 ]
      ~cancels:1 ()
  in
  fill st 67 every_slot;
  assert_that
    (S.run_sync (fake_game_steps st) (one_box 67))
    (is_error_and_holds
       (equal_to ~printer:Fun.id
          "the deposit of HOME 67 into game box 32: slots 5, refused, did not \
           go back to their slots; Pokémon HOME left open, unsaved"));
  assert_that
    (st.saves, st.holding, st.violations)
    (all_of
       [
         (fun (saves, _, _) -> assert_that saves (equal_to 0));
         (fun (_, held, _) -> assert_that (Option.is_some held) (equal_to true));
         (fun (_, _, v) -> assert_that v is_empty);
       ])

(* A refusal that stays after three As: stopped before any B, unsaved. *)
let test_refusal_stays _ =
  let st = make_state ~refuse_on:[ question_mark ] ~message_sticks:true () in
  run_boxes st;
  assert_that
    (S.run_sync (fake_game_steps st) run_cfg)
    (is_error_and_holds
       (equal_to ~printer:Fun.id
          "HOME's refusal stayed after 3 presses of A (the deposit of HOME 268 \
           into game box 25); Pokémon HOME left open, unsaved"));
  assert_that (st.saves, st.violations)
    (pair (equal_to ~printer:string_of_int 0) is_empty)

(* After the save the reader no longer sees slot 23's mark: the return goes
   round the Pokémon that stayed, not the marks, and logs the difference. *)
let test_marks_read_differently _ =
  let st = make_state ~marked:[ slot_name 61 23 ] ~marks_after_save:[] () in
  fill st 61 every_slot;
  let before = copy st in
  assert_that (S.run_sync (fake_game_steps st) (one_box 61)) is_ok;
  restored before st (one_box 61);
  clean st;
  assert_that
    (logged st "HOME box 61's no-entry")
    (elements_are
       [
         equal_to ~printer:Fun.id
           "HOME box 61's no-entry marks now read on slots none; returning \
            around slots 23, the Pokémon that stayed (marked or refused).";
       ])

(* A run stopped after its first save: HOME 61 holds only slot 23, game box
   32 the rest. The pair is skipped, nothing saved first, and the return
   restores box 61. *)
let test_resume_partial _ =
  let st = make_state ~marked:[ slot_name 61 23 ] () in
  fill st 61 every_slot;
  let before = copy st in
  let h = st.home.(61 - 1) and g = st.game.(32 - 1) in
  Array.iteri
    (fun k p ->
      if k <> 22 then (
        g.(k) <- p;
        h.(k) <- None))
    h;
  assert_that (S.run_sync (fake_game_steps st) (one_box 61)) is_ok;
  restored before st (one_box 61);
  clean st;
  assert_that (st.saves, st.reopens) (pair (equal_to 1) (equal_to 0))

(* Run 2026-12-10-01-dex-sync-testing-7 stopped after its first save: HOME 63
   kept its 13 marked slots, game box 32 holds the other 17 where they were. A
   rerun with home_start 63 skips the pair, saves nothing first, returns the
   17 around the marked slots, saves once and closes. *)
let box_63_run7_marks = [ 1; 2; 3; 6; 7; 13; 14; 15; 21; 22; 27; 28; 30 ]

let test_resume_partial_box_63 _ =
  let st = make_state ~marked:(List.map (slot_name 63) box_63_run7_marks) () in
  fill st 63 every_slot;
  let before = copy st in
  let h = st.home.(63 - 1) and g = st.game.(32 - 1) in
  Array.iteri
    (fun k p ->
      if not (List.mem (k + 1) box_63_run7_marks) then (
        g.(k) <- p;
        h.(k) <- None))
    h;
  assert_that (S.run_sync (fake_game_steps st) (one_box 63)) is_ok;
  restored before st (one_box 63);
  clean st;
  assert_that (st.saves, st.reopens) (pair (equal_to 1) (equal_to 0));
  assert_that
    (logged st "HOME 63 has nothing left")
    (elements_are
       [
         equal_to ~printer:Fun.id
           "HOME 63 has nothing left to move and game box 32 holds Pokémon: \
            already deposited (1/1).";
       ])

(* The odd living-dex boxes in one HOME session: 61 and 63 with their marks,
   65-66 joined as one range. Each range saves twice and reopens once; a later
   range reopens first; HOME closes once, after the last. *)
let session_ranges =
  Pokemon_home.Box_sync_options.ranges_of_boxes ~game_boxes:32
    [ 61; 63; 65; 66 ]

let session_boxes st boxes = List.iter (fun b -> fill st b every_slot) boxes

let test_ranges_one_session _ =
  let marked = slot_name 61 23 :: List.map (slot_name 63) box_63_marks in
  let st = make_state ~marked () in
  session_boxes st [ 61; 63; 65; 66 ];
  let before = copy st in
  assert_that (S.run_ranges (fake_game_steps st) session_ranges) is_ok;
  List.iter (restored before st) session_ranges;
  clean st;
  assert_that (st.saves, st.reopens) (pair (equal_to 6) (equal_to 5));
  assert_that (logged st "Deposited")
    (elements_are
       (List.map (equal_to ~printer:Fun.id)
          [
            "Deposited HOME 61 -> game box 32 (1/1).";
            "Deposited HOME 63 -> game box 32 (1/1).";
            "Deposited HOME 65 -> game box 32 (1/2).";
            "Deposited HOME 66 -> game box 31 (2/2).";
          ]))

(* A failed range stops the session there, HOME open: the ranges before it
   are back in HOME and saved, the ones after it untouched. *)
let test_ranges_stop_at_failure _ =
  let st = make_state () in
  session_boxes st [ 61; 65; 66 ];
  let before = copy st in
  assert_that
    (S.run_ranges (fake_game_steps st) session_ranges)
    (is_error_and_holds
       (equal_to ~printer:Fun.id
          "HOME box 63 and game box 32 are both empty; Pokémon HOME left open, \
           unsaved"));
  assert_that
    (List.map (fun b -> st.home.(b - 1) = before.(b - 1)) [ 61; 65; 66 ])
    (each (equal_to true));
  assert_that
    (box_empty st.game.(31), st.violations)
    (pair (equal_to true) is_empty);
  assert_that (st.saves, st.closed) (pair (equal_to 2) (equal_to false));
  assert_that (logged st "Deposited HOME 65") is_empty

(* Kept in the game: every box in its game box, slot for slot, HOME's boxes
   empty, one save, no reopen, nothing returned, HOME closed. *)
let kept_in_game before st cfg =
  all_of
    [
      field
        (fun () -> game_boxes st cfg)
        (elements_are (List.map (fun b -> equal_to before.(b - 1)) (range cfg)));
      field
        (fun () -> List.map box_empty (home_boxes st cfg))
        (each (equal_to true));
      field (fun () -> logged st "Returned") is_empty;
      field (fun () -> st.reopens) (equal_to ~printer:string_of_int 0);
    ]
    ();
  clean st

let keep cfgs st =
  S.run_ranges ~after_deposit:Keep_in_game (fake_game_steps st) cfgs

let test_keep_in_game _ =
  let st = make_state () in
  run_boxes st;
  let before = copy st in
  assert_that (keep [ run_cfg ] st) is_ok;
  kept_in_game before st run_cfg;
  assert_that st.saves (equal_to ~printer:string_of_int 1)

(* Box 61's marked slot 23 stays in HOME; the other 29 stay in game box 32. *)
let test_keep_in_game_marked _ =
  let st = make_state ~marked:[ slot_name 61 23 ] () in
  fill st 61 every_slot;
  assert_that (keep [ one_box 61 ] st) is_ok;
  clean st;
  let names box = List.filter_map Fun.id (Array.to_list box) in
  assert_that
    (names st.home.(60))
    (elements_are [ equal_to ~printer:Fun.id (slot_name 61 23) ]);
  assert_that
    (List.length (names st.game.(31)))
    (equal_to ~printer:string_of_int 29);
  assert_that (st.saves, st.reopens) (pair (equal_to 1) (equal_to 0))

(* A run before deposited and saved every pair: nothing to save, HOME closed. *)
let test_keep_in_game_resume _ =
  let st = make_state () in
  run_boxes st;
  let before = copy st in
  List.iter (deposited st run_cfg) (range run_cfg);
  assert_that (keep [ run_cfg ] st) is_ok;
  kept_in_game before st run_cfg;
  assert_that (st.saves, st.presses > 0) (pair (equal_to 0) (equal_to true));
  assert_that
    (logged st "Nothing deposited")
    (elements_are
       [
         equal_to ~printer:Fun.id
           "Nothing deposited: every game box holds its HOME box already; \
            closing without saving.";
       ])

let test_keep_in_game_resume_some _ =
  let st = make_state () in
  run_boxes st;
  let before = copy st in
  List.iter (deposited st run_cfg) [ 261; 262; 263 ];
  assert_that (keep [ run_cfg ] st) is_ok;
  kept_in_game before st run_cfg;
  assert_that st.saves (equal_to ~printer:string_of_int 1)

(* A failed check leaves HOME open and unsaved, as on the round trip. *)
let test_keep_in_game_both_empty _ =
  let st = make_state () in
  assert_that
    (keep [ one_box 91 ] st)
    (is_error_and_holds
       (equal_to ~printer:Fun.id
          "HOME box 91 and game box 32 are both empty; Pokémon HOME left open, \
           unsaved"));
  assert_that (st.saves, st.closed) (pair (equal_to 0) (equal_to false))

(* A second range would land on the game boxes the first filled: refused
   before anything is pressed. *)
let test_keep_in_game_one_range _ =
  let st = make_state () in
  session_boxes st [ 61; 63; 65; 66 ];
  assert_that (keep session_ranges st) is_error;
  assert_that
    (st.presses, st.saves, st.closed)
    (all_of
       [
         (fun (presses, _, _) -> assert_that presses (equal_to 0));
         (fun (_, saves, _) -> assert_that saves (equal_to 0));
         (fun (_, _, closed) -> assert_that closed (equal_to false));
       ])

let keep_option pairs =
  Result.map Pokemon_home.Box_sync_options.after_deposit
    (Run_options.check
       (Pokemon_home.Box_sync_options.decls ~game_boxes:32)
       pairs)

let test_keep_in_game_option _ =
  assert_that
    (List.map keep_option
       [
         [ ("keep_in_game", "true") ];
         [ ("keep_in_game", "false") ];
         [];
         [ ("keep_in_game", "yes") ];
       ])
    (elements_are
       [
         is_ok_and_holds (equal_to S.Keep_in_game);
         is_ok_and_holds (equal_to S.Return_to_home);
         is_ok_and_holds (equal_to S.Return_to_home);
         is_error;
       ])

let ranges_option pairs =
  Result.bind
    (Run_options.check
       (Pokemon_home.Box_sync_options.decls ~game_boxes:32)
       pairs)
    (Pokemon_home.Box_sync_options.of_options ~game_boxes:32)

(* Kept in the game: one range, of one box or several; a list that makes two
   ranges is refused, and taken on the round trip. *)
let test_keep_in_game_ranges _ =
  let keep = ("keep_in_game", "true") in
  assert_that
    (List.map ranges_option
       [
         [ keep; ("home_start", "91"); ("box_count", "1") ];
         [ keep; ("home_boxes", "91,92") ];
         [ keep; ("home_boxes", "91,93") ];
         [ ("home_boxes", "91,93") ];
       ])
    (elements_are
       [
         is_ok_and_holds (equal_to [ one_box 91 ]);
         is_ok_and_holds (equal_to [ { (one_box 91) with S.box_count = 2 } ]);
         is_error;
         is_ok_and_holds (equal_to [ one_box 91; one_box 93 ]);
       ])

let all_slots = List.init slots succ
let without gone = List.filter (fun n -> not (List.mem n gone)) all_slots

let seen ?(marked = []) ?(refused = []) ?(empty = []) home_box :
    Pokemon_home.Box_observation.t =
  {
    home_box;
    moved = without (marked @ refused @ empty);
    marked;
    refused;
    empty;
  }

let observes boxes result =
  assert_that result
    (is_ok_and_holds (elements_are (List.map (fun b -> equal_to b) boxes)))

(* Whole boxes: the full ones, and 269's two Pokémon (slots 2 and 3). Box 268
   goes whole too, its empty slots read before the move. *)
let test_observes_whole_boxes _ =
  let st = make_state () in
  run_boxes st;
  let slot (row, col) = idx row col + 1 in
  observes
    (List.map seen [ 261; 262; 263; 264; 265; 266; 267 ]
    @ [
        seen 268 ~empty:(without (List.map slot home_268));
        seen 269 ~empty:(without [ 2; 3 ]);
      ])
    (S.run_sync (fake_game_steps st) run_cfg)

(* Box 65 around its eight marks, slot 30 empty. *)
let test_observes_marks _ =
  let st = make_state ~marked:(List.map (slot_name 65) box_65_marks) () in
  fill st 65 (List.filter (fun p -> p <> (4, 5)) every_slot);
  observes
    [ seen 65 ~marked:box_65_marks ~empty:[ 30 ] ]
    (S.run_sync (fake_game_steps st) (one_box 65))

(* Box 67: slots 6, 7 and 9 marked, slot 5 refused alone. Box 268's whole box
   refused: slot 7 refused alone, no mark. *)
let test_observes_refusals _ =
  let st =
    make_state
      ~marked:(List.map (slot_name 67) box_67_marks)
      ~refuse_on:[ slot_name 67 5 ]
      ()
  in
  fill st 67 every_slot;
  observes
    [ seen 67 ~marked:box_67_marks ~refused:[ 5 ] ]
    (S.run_sync (fake_game_steps st) (one_box 67));
  let st = make_state ~refuse_on:[ question_mark ] () in
  fill st 268 every_slot;
  observes
    [ seen 268 ~refused:[ 7 ] ]
    (S.run_sync (fake_game_steps st) (one_box 268))

let session_marked = slot_name 61 23 :: List.map (slot_name 63) box_63_marks

let session_seen =
  [ seen 61 ~marked:[ 23 ]; seen 63 ~marked:box_63_marks; seen 65; seen 66 ]

(* Every range's boxes, in order; the same when they stay in the game. *)
let test_observes_ranges _ =
  let st = make_state ~marked:session_marked () in
  session_boxes st [ 61; 63; 65; 66 ];
  observes session_seen (S.run_ranges (fake_game_steps st) session_ranges);
  let st = make_state ~marked:[ slot_name 61 23 ] () in
  fill st 61 every_slot;
  observes [ seen 61 ~marked:[ 23 ] ] (keep [ one_box 61 ] st)

(* A pair a run before deposited is skipped and not observed. *)
let test_observes_resume _ =
  let st = make_state () in
  run_boxes st;
  List.iter (deposited st run_cfg) [ 261; 262; 263 ];
  assert_that
    (Result.map
       (List.map (fun (o : Pokemon_home.Box_observation.t) -> o.home_box))
       (keep [ run_cfg ] st))
    (is_ok_and_holds
       (elements_are (List.map equal_to [ 264; 265; 266; 267; 268; 269 ])))

(* A whole box whose slots do not read still moves; it is not observed. *)
let test_unread_whole_box _ =
  let st = make_state () in
  fill st 65 every_slot;
  let steps = fake_game_steps st in
  let partial =
    { steps.partial with read_occupied = (fun _ -> Error "unsteady") }
  in
  let before = copy st in
  observes [] (S.run_sync { steps with partial } (one_box 65));
  restored before st (one_box 65);
  assert_that
    (logged st "HOME box 65's slots unread")
    (elements_are
       [
         equal_to ~printer:Fun.id
           "HOME box 65's slots unread before its move (unsteady): not \
            observed.";
       ])

module Audit = Home_living_index.Slot_audit
module Audit_format = Home_living_index.Slot_audit_format

(* A run's observations as the program logs them, read back from the log among
   its other lines and folded into the audit: one row per slot of each box. *)
let test_observations_fold _ =
  let st = make_state ~marked:session_marked () in
  session_boxes st [ 61; 63; 65; 66 ];
  let observed =
    Result.get_ok (S.run_ranges (fake_game_steps st) session_ranges)
  in
  let log =
    String.concat "\n"
      (List.rev st.logs @ Audit_format.log_lines Audit.Violet observed)
  in
  let audit =
    Result.map
      (fun (game, seen) -> (game, Audit.fold Audit.empty game seen))
      (Audit_format.observations_of_text log)
  in
  let outcomes (game, audit) =
    ( game,
      List.length (Audit.places audit),
      List.map
        (fun (box, slot) -> Audit.outcome audit Violet { box; slot })
        [ (61, 22); (61, 23); (63, 30); (66, 30) ],
      Audit.outcome audit Scarlet { box = 61; slot = 22 } )
  in
  assert_that
    (Result.map outcomes audit)
    (equal_to
       (Ok
          ( Audit.Violet,
            4 * slots,
            [ Some Audit.Moved; Some Marked; Some Marked; Some Moved ],
            None )))

let test_no_ranges _ =
  let st = make_state () in
  assert_that (S.run_ranges (fake_game_steps st) []) is_error;
  assert_that st.closed (equal_to false)

let () =
  run_test_tt_main
    ("box_sync"
    >::: [
           "shortest delta" >:: test_shortest_delta;
           "validate config" >:: test_validate_config;
           "full sync" >:: test_full_sync;
           "presses: two full boxes" >:: test_presses;
           "the run's boxes: a walk off row 0 column 0"
           >:: test_run_boxes_routes;
           "a cursor off the corners after a drop" >:: test_cursor_off_corner;
           "a walk that does not land: stops before selecting"
           >:: test_walk_lost;
           "run -5: the '?' warning accepted" >:: test_warning_accepted;
           "the '?' warning stays: an error, unsaved" >:: test_warning_stays;
           "the '?' warning at every drop: held, unsaved"
           >:: test_warning_every_drop;
           "a refused whole box: one at a time, the refused one stays"
           >:: test_refusal;
           "a refusal that stays: an error, unsaved" >:: test_refusal_stays;
           "marks: box 67, a refused group one at a time"
           >:: test_partial_refusal;
           "marks: a refused single not put back: unsaved"
           >:: test_single_not_put_back;
           "resume after every deposit" >:: test_resume_after_deposits;
           "resume after some deposits" >:: test_resume_after_some_deposits;
           "a half-returned box" >:: test_half_returned_box;
           "a pair both empty" >:: test_both_empty;
           "refuses a non-empty game box" >:: test_refuses_non_empty_game_box;
           "marks: a mixed box" >:: test_mixed_box;
           "marks: five in one box" >:: test_five_marks;
           "marks: box 65, the last group under an empty slot"
           >:: test_last_group_under_empty_slot;
           "marks: none, the whole box" >:: test_no_marks;
           "marks: every slot, nothing moved" >:: test_all_marked;
           "marks: the '?' warning at a drop" >:: test_partial_warning_accepted;
           "marks: read differently on the return"
           >:: test_marks_read_differently;
           "marks: resume after a part deposit" >:: test_resume_partial;
           "marks: resume run 7's box 63" >:: test_resume_partial_box_63;
           "ranges: the odd boxes in one HOME session"
           >:: test_ranges_one_session;
           "ranges: a failed range stops the session, HOME open"
           >:: test_ranges_stop_at_failure;
           "ranges: none is an error" >:: test_no_ranges;
           "kept in the game: deposit, one save, close" >:: test_keep_in_game;
           "kept in the game: a marked Pokémon stays in HOME"
           >:: test_keep_in_game_marked;
           "kept in the game: resume after every deposit, no save"
           >:: test_keep_in_game_resume;
           "kept in the game: resume after some deposits"
           >:: test_keep_in_game_resume_some;
           "kept in the game: a pair both empty, HOME open"
           >:: test_keep_in_game_both_empty;
           "kept in the game: two ranges refused"
           >:: test_keep_in_game_one_range;
           "kept in the game: the option" >:: test_keep_in_game_option;
           "kept in the game: the option's ranges" >:: test_keep_in_game_ranges;
           "observations: whole boxes and their empty slots"
           >:: test_observes_whole_boxes;
           "observations: a box around its marks" >:: test_observes_marks;
           "observations: refused alone, in a group and in a whole box"
           >:: test_observes_refusals;
           "observations: every range, and kept in the game"
           >:: test_observes_ranges;
           "observations: a pair deposited before is not observed"
           >:: test_observes_resume;
           "observations: an unread whole box moves, not observed"
           >:: test_unread_whole_box;
           "observations: logged, read back and folded into the audit"
           >:: test_observations_fold;
         ])

module B = Box_view
module Text = Box_sync_text

let ( let* ) = Result.bind

type config = { home_start : int; box_count : int; game_boxes : int }
type after_deposit = Return_to_home | Keep_in_game
type box_step = Prev_box | Next_box
type fill = Box_pane.fill = Empty | Holds_pokemon

type game_steps = {
  ensure_multi_select : unit -> (unit, string) result;
  goto_home_box : int -> (unit, string) result;
  expect_home_box : int -> (unit, string) result;
  expect_pane_empty : B.pane -> string -> (unit, string) result;
  expect_pane_occupied : B.pane -> string -> (unit, string) result;
  read_pane : B.pane -> (fill, string) result;
  find_cursor : B.pane -> (B.slot, string) result;
  walk : Wire.button list -> unit;
  expect_cursor : B.slot -> (unit, string) result;
  move_cursor_right_pane : unit -> unit;
  move_cursor_left_pane : unit -> unit;
  shift_box : box_step -> int -> unit;
  select_full_box : Cursor_route.corner -> unit;
  drop_box : unit -> unit;
  await_drop : B.pane -> Home_message.drop;
  dismiss_message : unit -> bool;
  save : unit -> (unit, string) result;
  reopen_game : unit -> (unit, string) result;
  close : unit -> (unit, string) result;
  partial : Partial_box.game_steps;
  log : string -> unit;
}

let validate_config cfg =
  if cfg.game_boxes < 1 then Error "game_boxes must be at least 1"
  else if cfg.home_start < 1 || cfg.home_start > Box_pane.home_boxes then
    Error
      (Printf.sprintf "home_start %d is outside 1..%d" cfg.home_start
         Box_pane.home_boxes)
  else if cfg.box_count < 1 || cfg.box_count > cfg.game_boxes then
    Error
      (Printf.sprintf "box_count %d is outside 1..%d" cfg.box_count
         cfg.game_boxes)
  else if cfg.home_start + cfg.box_count - 1 > Box_pane.home_boxes then
    Error
      (Printf.sprintf "HOME boxes %d..%d exceed %d" cfg.home_start
         (cfg.home_start + cfg.box_count - 1)
         Box_pane.home_boxes)
  else Ok ()

let shortest_delta = Box_pane.shortest_delta

let settle_drop steps ~from what =
  Home_message.settle_drop
    {
      await_drop = (fun () -> steps.await_drop from);
      drop = steps.drop_box;
      dismiss = steps.dismiss_message;
      log = steps.log;
    }
    ~what

(* From the cursor's slot on [from] to [pane]'s nearer top corner: after a drop
   HOME leaves the cursor on the group's first Pokémon, and a selection started
   there misses the columns and rows before it. *)
let walk_to_corner steps ~from ~pane =
  let* at = steps.find_cursor from in
  let route = Cursor_route.plan ~from:at ~pane in
  steps.walk route.route;
  let* () = steps.expect_cursor (Cursor_route.corner_slot pane route.corner) in
  Ok route.corner

(* Pages the game's box while the cursor is on it, reads it, walks to a corner
   of HOME's box, pages that and reads it. *)
let deposit_fills steps cfg i =
  if i = 0 then steps.move_cursor_right_pane ();
  steps.shift_box Prev_box 1;
  let* game = steps.read_pane Game_box in
  let* corner = walk_to_corner steps ~from:Game_box ~pane:Home_box in
  if i > 0 then steps.shift_box Next_box 1;
  let* () = steps.expect_home_box (cfg.home_start + i) in
  let* home = steps.read_pane Home_box in
  Ok (game, home, corner)

let move_whole_box steps ~home_box ~game_box corner =
  let occupied = steps.partial.read_occupied Home_box in
  steps.select_full_box corner;
  steps.move_cursor_right_pane ();
  steps.drop_box ();
  let what =
    Printf.sprintf "the deposit of HOME %d into game box %d" home_box game_box
  in
  let* settled = settle_drop steps ~from:Home_box what in
  if settled = Refused_held then
    let* seen =
      Partial_box.deposit_refused_box steps.partial ~home_box ~game_box
    in
    Ok (Some (Box_observation.of_deposit ~home_box seen))
  else
    let* () =
      steps.expect_pane_empty Home_box
        (Printf.sprintf "HOME box %d did not empty after deposit" home_box)
    in
    let* () =
      steps.expect_pane_occupied Game_box
        (Printf.sprintf "game box %d did not receive Pokémon" game_box)
    in
    Ok (Box_observation.of_whole_box ~log:steps.log ~home_box occupied)

let move_into_game steps cfg i corner =
  let home_box = cfg.home_start + i in
  let game_box = cfg.game_boxes - i in
  let* marks = steps.partial.read_marks () in
  let* observed =
    if marks = [] then move_whole_box steps ~home_box ~game_box corner
    else
      let* seen =
        Partial_box.deposit steps.partial ~marks ~home_box ~game_box
      in
      Ok (Some (Box_observation.of_deposit ~home_box seen))
  in
  steps.log
    (Text.deposited ~home_box ~game_box ~nth:(i + 1) ~count:cfg.box_count);
  Ok observed

(* What a deposit pass did with one pair of boxes. *)
type deposit = Moved_now of Box_observation.t option | Already_deposited

let skip_deposited steps cfg i =
  let* _ = walk_to_corner steps ~from:Home_box ~pane:Game_box in
  steps.log
    (Text.already_deposited ~home_box:(cfg.home_start + i)
       ~game_box:(cfg.game_boxes - i) ~nth:(i + 1) ~count:cfg.box_count);
  Ok Already_deposited

(* A pair a run before deposited (HOME's box empty or holding only marked
   Pokémon, the game's holding) is skipped, and not observed. Otherwise both
   empty or both holding (a box half returned among them) is an error. *)
let deposit_one steps cfg i =
  let home_box = cfg.home_start + i in
  let game_box = cfg.game_boxes - i in
  let* game, home, corner = deposit_fills steps cfg i in
  match (game, home) with
  | Empty, Holds_pokemon ->
      Result.map
        (fun seen -> Moved_now seen)
        (move_into_game steps cfg i corner)
  | Holds_pokemon, Empty -> skip_deposited steps cfg i
  | Empty, Empty -> Error (Text.both_empty ~home_box ~game_box)
  | Holds_pokemon, Holds_pokemon ->
      let* partly = Partial_box.deposited steps.partial in
      if partly then skip_deposited steps cfg i
      else Error (Text.both_hold ~home_box ~game_box)

(* The first return starts on the game's box; a later one pages HOME's box
   while the cursor is on it after the drop, walks to a corner of the game's
   box and pages that. *)
let to_return_pair steps i =
  if i = 0 then walk_to_corner steps ~from:Game_box ~pane:Game_box
  else (
    steps.shift_box Prev_box 1;
    let* corner = walk_to_corner steps ~from:Home_box ~pane:Game_box in
    steps.shift_box Next_box 1;
    Ok corner)

let return_whole_box steps ~home_box ~game_box corner =
  let* () =
    steps.expect_pane_occupied Game_box
      (Printf.sprintf "game box %d is empty before return" game_box)
  in
  steps.select_full_box corner;
  steps.move_cursor_left_pane ();
  steps.drop_box ();
  let* _ =
    settle_drop steps ~from:Game_box
      (Printf.sprintf "the return of game box %d into HOME %d" game_box home_box)
  in
  let* () =
    steps.expect_pane_occupied Home_box
      (Printf.sprintf "HOME box %d did not receive returned Pokémon" home_box)
  in
  steps.expect_pane_empty Game_box
    (Printf.sprintf "game box %d did not empty after return" game_box)

let return_one steps cfg i =
  let home_last = cfg.home_start + cfg.box_count - 1 in
  let game_last = cfg.game_boxes - cfg.box_count + 1 in
  let home_box = home_last - i in
  let game_box = game_last + i in
  let* corner = to_return_pair steps i in
  let* () = steps.expect_home_box home_box in
  let* home = steps.read_pane Home_box in
  let* () =
    match home with
    | Empty -> return_whole_box steps ~home_box ~game_box corner
    | Holds_pokemon -> Partial_box.return steps.partial ~home_box ~game_box
  in
  steps.log
    (Text.returned ~home_box ~game_box ~nth:(i + 1) ~count:cfg.box_count);
  Ok ()

let rec each_index n f i acc =
  if i >= n then Ok (List.rev acc)
  else
    let* x = f i in
    each_index n f (i + 1) (x :: acc)

(* The number of boxes moved now, and what was observed of them. *)
let deposit_pass steps cfg =
  let* () = steps.ensure_multi_select () in
  let* () = steps.goto_home_box cfg.home_start in
  let* pairs = each_index cfg.box_count (deposit_one steps cfg) 0 [] in
  let moved = List.filter (fun d -> d <> Already_deposited) pairs in
  let observed = function
    | Moved_now seen -> seen
    | Already_deposited -> None
  in
  Ok (List.length moved, List.filter_map observed pairs)

(* After a reopen: HOME's last box, the game's box 1 paged back to its last. *)
let return_from_menu steps cfg =
  let home_last = cfg.home_start + cfg.box_count - 1 in
  let* () = steps.ensure_multi_select () in
  let* () = steps.goto_home_box home_last in
  steps.move_cursor_right_pane ();
  steps.shift_box Prev_box cfg.box_count;
  Ok ()

(* Nothing deposited leaves the boxes as the last pair's skip did: HOME's last
   box, the cursor on the game's last box. *)
let save_and_reopen steps cfg ~deposited =
  if deposited = 0 then (
    steps.log (Text.nothing_deposited "returning without saving first.");
    Ok ())
  else
    let* () = steps.save () in
    let* () = steps.reopen_game () in
    return_from_menu steps cfg

(* One range, from its boxes to HOME's main menu after the second save. *)
let sync_range steps cfg =
  let* deposited, observed = deposit_pass steps cfg in
  let* () = save_and_reopen steps cfg ~deposited in
  let* _ = each_index cfg.box_count (return_one steps cfg) 0 [] in
  let* () = steps.save () in
  Ok observed

(* One range left in the game: from its boxes to HOME's main menu after the one
   save, or still on the boxes, nothing to save, when every pair was deposited
   by a run before. *)
let deposit_range steps cfg =
  let* deposited, observed = deposit_pass steps cfg in
  if deposited = 0 then (
    steps.log (Text.nothing_deposited "closing without saving.");
    Ok observed)
  else Result.map (fun () -> observed) (steps.save ())

let validate_ranges = function
  | [] -> Error "no HOME boxes to sync"
  | cfgs ->
      List.fold_left
        (fun acc cfg -> Result.bind acc (fun () -> validate_config cfg))
        (Ok ()) cfgs

let validate_run after_deposit cfgs =
  let* () = validate_ranges cfgs in
  match (after_deposit, cfgs) with
  | Keep_in_game, _ :: _ :: _ ->
      Error
        "Pokémon kept in the game take one range of consecutive HOME boxes: a \
         second range would map onto the game boxes the first one filled"
  | (Keep_in_game | Return_to_home), _ -> Ok ()

(* A later range reopens the game's boxes from HOME's main menu. *)
let run_ranges ?(after_deposit = Return_to_home) steps cfgs =
  let* () = validate_run after_deposit cfgs in
  let range =
    match after_deposit with
    | Return_to_home -> sync_range
    | Keep_in_game -> deposit_range
  in
  let after_reopen acc cfg =
    let* before = acc in
    let* () = steps.reopen_game () in
    let* observed = range steps cfg in
    Ok (before @ observed)
  in
  let* observed =
    match cfgs with
    | [] -> Ok []
    | first :: rest -> List.fold_left after_reopen (range steps first) rest
  in
  let* () = steps.close () in
  Ok observed

let run_sync steps cfg = run_ranges steps [ cfg ]

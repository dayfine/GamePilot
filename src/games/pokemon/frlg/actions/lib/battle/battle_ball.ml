open Frlg_readers
module M = Menu_input

type choice = Named | On_row of { row : int; master_ok : bool }
type outcome = Thrown of string | Not_thrown of string

type game_steps = {
  open_balls : unit -> unit;
  move_to_ball : string -> bool;
  move_to_top : unit -> unit;
  move_down : int -> unit;
  read_cursor : unit -> string option;
  close_bag : unit -> unit;
  throw_at_cursor : unit -> unit;
}

let master_ball = "master-ball"
let named_master slug = slug = master_ball
let reads slug shown = Option.is_some (Bag_items.display_name [ shown ] slug)
let cancel_row = "CANCEL"

(* A row drawn late reads no name: the list is read once more from its top. *)
let found steps ball =
  steps.move_to_ball ball
  || (steps.move_to_top ();
      steps.move_to_ball ball)

let ball_under_cursor steps choice ball =
  match (choice, steps.read_cursor ()) with
  | _, None -> Error "the ball under the cursor does not read"
  | _, Some shown when shown = cancel_row -> Error "no ball on that row"
  | Named, Some shown when not (reads ball shown) ->
      Error (Printf.sprintf "%s is under the cursor, not %s" shown ball)
  | On_row { master_ok = false; _ }, Some shown when reads master_ball shown ->
      Error "the row holds a Master Ball, which the plan does not name"
  | _, Some shown -> Ok shown

let choose steps choice ball =
  match choice with
  | Named when not (found steps ball) ->
      Error (Printf.sprintf "no %s found in the Poké Balls pocket" ball)
  | Named -> ball_under_cursor steps choice ball
  | On_row { row; _ } ->
      steps.move_down row;
      ball_under_cursor steps choice ball

let throw_with steps ~log choice ball =
  steps.open_balls ();
  match choose steps choice ball with
  | Ok shown ->
      log (Printf.sprintf "Bag: throwing the %s (asked for %s)." shown ball);
      steps.throw_at_cursor ();
      Thrown shown
  | Error why ->
      log ("Bag: no ball thrown: " ^ why ^ ".");
      steps.close_bag ();
      Not_thrown why

(* The fork's taps here: 160 ms held, then 640 ms. *)
let throw_press_ms = 640

(* A on USE until the battle's text box is back: the fork presses it once, but
   on mGBA the USE menu sometimes drops that A (mg-02 testing run 11: nine
   "throws" in a row left the bag open, its ball not thrown). *)
let use_presses = 4
let menu_tap = M.hold ~hold_ms:M.tap_hold_ms ~cooldown_ms:M.tap_release_ms

let open_balls () =
  ignore
    (Effects.submit (List.map menu_tap Frlg_battle.Battle_cursor.bag)
      : Wire.batch_done);
  ignore (M.await_screen ~code:"no_bag" "the bag" Bag_screen.bag_open);
  Bag_items.pocket_top Poke_balls

let move_to_ball ball =
  Result.is_ok (Menu_step.result (fun () -> Bag_items.select ball))

let throw_at_cursor () =
  M.press ~cooldown_ms:throw_press_ms Wire.A;
  M.press_until ~max_presses:use_presses ~code:"capture_no_throw" "the throw"
    Wire.A ~cooldown_ms:throw_press_ms Battle_screen.battle_text_box

let console_game_steps =
  {
    open_balls;
    move_to_ball;
    move_to_top = Bag_items.to_top;
    move_down = M.taps Wire.Down;
    read_cursor = (fun () -> Bag_items.cursor_name Poke_balls);
    close_bag = (fun () -> M.close "the bag" Bag_screen.bag_open);
    throw_at_cursor;
  }

let throw ~log choice ball =
  Menu_step.result (fun () -> throw_with console_game_steps ~log choice ball)

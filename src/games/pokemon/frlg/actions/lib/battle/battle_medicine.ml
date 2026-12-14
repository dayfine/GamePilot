open Frlg_readers
module M = Menu_input
module C = Menu_cursor

type outcome = Used of { held : int option } | Not_held

(* pokefirered: BAG, the Items pocket (its top, the item read down to, unless
   the cursor is on it already), A and USE
   on its battle menu (USE / CANCEL, src/item_menu.c), the party list opened to
   use it on (PARTY_ACTION_USE_ITEM, its cursor where the last list left it),
   the first row chosen, then the HP bar's fill and "...'s HP was restored by
   N point(s)." (ItemUseCB_Medicine, src/party_menu.c), which waits for a press
   before the battle comes back. *)

let menu_tap = M.hold ~hold_ms:M.tap_hold_ms ~cooldown_ms:M.tap_release_ms

let tap buttons =
  ignore (Effects.submit (List.map menu_tap buttons) : Wire.batch_done)

(* A on the item, then A on USE until the party list shows: Capture_steps'
   throw presses, whose battle menu (USE / CANCEL) is the same and sometimes
   drops an A on mGBA. *)
let use_press_ms = 640
let use_presses = 4

(* The member on the field is the party list's first row in battle. *)
let active_row = 1
let use_message_ms = 10_000

(* B through the message until the battle shows: a press a little slower than
   the text's, so one lands after the HP message waits. *)
let back_press_ms = 500
let back_presses = 8

type at_cursor = Under_cursor of { held : int option } | Elsewhere

type game_steps = {
  open_items : unit -> unit;
  read_cursor : string -> at_cursor;
  search : string -> int option;
  close_bag : unit -> unit;
  use_at_cursor : row:int -> string -> unit;
  use_found : row:int -> string -> unit;
}

(* The pocket keeps its cursor through the battle (pokefirered's
   gBagMenuState, a cursor and scroll per pocket), so the BAG's top is left
   only where a search needs it. *)
let open_items () =
  tap Frlg_battle.Battle_cursor.bag;
  ignore (M.await_screen ~code:"no_bag" "the bag" Bag_screen.bag_open);
  Bag_items.turn_to Items

let read_cursor item =
  match Bag_items.row_at_cursor item with
  | Some row -> Under_cursor { held = Bag_items.count_on_row row }
  | None -> Elsewhere

let search item =
  Bag_items.to_top ();
  Bag_items.count_in_pocket item

let close_bag () = M.close "the bag" Bag_screen.bag_open

(* A on the item under the cursor, then USE. *)
let choose_use item =
  M.press ~cooldown_ms:use_press_ms Wire.A;
  M.press_until ~max_presses:use_presses ~code:"no_party"
    ("the party to use " ^ item ^ " on")
    Wire.A ~cooldown_ms:use_press_ms Party_menu.party_menu

(* The member on [row] chosen, the prompt gone: the HP message shows, then B
   until the battle is back. A fainted member's row takes a revive
   (ItemUseCB_Medicine, as for any HP medicine). *)
let on_row ~row item =
  C.move_to ~code:"no_party" C.party row;
  M.press Wire.A;
  (match
     Effects.await ~timeout_ms:use_message_ms (fun m ->
         not (Party_menu.party_menu m))
   with
  | Holds _ -> ()
  | Timeout ->
      M.fail "medicine_not_used" (item ^ ": the party list kept its prompt"));
  M.press_until ~max_presses:back_presses ~code:"medicine_no_battle"
    ("the battle after " ^ item)
    Wire.B ~cooldown_ms:back_press_ms Battle_screen.battle_shows

let use_at_cursor ~row item =
  choose_use item;
  on_row ~row item

let use_found ~row item =
  Bag_items.to_top ();
  Bag_items.select item;
  use_at_cursor ~row item

let console_game_steps =
  { open_items; read_cursor; search; close_bag; use_at_cursor; use_found }

let search_and_use steps ~log ~row item =
  match steps.search item with
  | Some 0 ->
      log ("Bag: no " ^ item ^ " in the Items pocket.");
      steps.close_bag ();
      Not_held
  | held ->
      steps.use_found ~row item;
      Used { held }

(* The cursor's row first: the pocket keeps its cursor through the battle, so
   a repeat use finds the item there and goes straight to USE; another row
   (the last one used, the list closed up) searches. *)
let use steps ~log ?(row = active_row) item =
  steps.open_items ();
  match steps.read_cursor item with
  | Under_cursor { held } ->
      log ("Bag: " ^ item ^ " under the cursor.");
      steps.use_at_cursor ~row item;
      Used { held }
  | Elsewhere -> search_and_use steps ~log ~row item

let use_on_row ~log ~row item =
  Menu_step.result (fun () -> use console_game_steps ~log ~row item)

let use_on_active ~log item = use_on_row ~log ~row:active_row item

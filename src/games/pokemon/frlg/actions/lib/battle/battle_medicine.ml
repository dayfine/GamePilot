open Frlg_readers
module M = Menu_input
module C = Menu_cursor

type outcome = Used of { held : int option } | Not_held

(* pokefirered: BAG, the Items pocket's top, the item read down to, A and USE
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

let open_items () =
  tap Frlg_battle.Battle_cursor.bag;
  ignore (M.await_screen ~code:"no_bag" "the bag" Bag_screen.bag_open);
  Bag_items.pocket_top Items

let close_bag () = M.close "the bag" Bag_screen.bag_open

let choose_use item =
  Bag_items.to_top ();
  Bag_items.select item;
  M.press ~cooldown_ms:use_press_ms Wire.A;
  M.press_until ~max_presses:use_presses ~code:"no_party"
    ("the party to use " ^ item ^ " on")
    Wire.A ~cooldown_ms:use_press_ms Party_menu.party_menu

(* The prompt gone: the HP message shows, then B until the battle is back. *)
let on_active item =
  C.move_to ~code:"no_party" C.party active_row;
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

let use ~log item =
  open_items ();
  match Bag_items.count_in_pocket item with
  | Some 0 ->
      log ("Bag: no " ^ item ^ " in the Items pocket.");
      close_bag ();
      Not_held
  | held ->
      choose_use item;
      on_active item;
      Used { held }

let use_on_active ~log item = Menu_step.result (fun () -> use ~log item)

open Frlg_readers
module M = Menu_input

let register_row = 1
let list_shown m = Bag_screen.pocket m <> None

let toggled ~registered item =
  if registered = Some item then None else Some item

let after_toggles ~registered items =
  List.fold_left
    (fun registered item -> toggled ~registered item)
    registered items

let register_in_menu item =
  Bag_items.choose_in_item_menu item register_row;
  ignore
    (M.await_screen ~code:"no_bag" "the list after REGISTER" list_shown
      : Effects.measurements)

let is_other item = function
  | Some name -> name <> "CANCEL" && Bag_items.display_name [ name ] item = None
  | None -> false

(* From the list's top: the top row's key item, or the second row's when the
   top is the item itself. *)
let to_other item =
  if Bag_items.row_at_cursor item <> None then
    M.press_until ~max_presses:3 ~code:"no_pocket" "the list's second row"
      Wire.Down ~cooldown_ms:M.tap_release_ms (fun m ->
        Bag_screen.cursor_row m = Some 1);
  match Bag_items.cursor_name Key_items with
  | Some name when is_other item (Some name) -> name
  | _ ->
      M.fail "no_other_key_item"
        (item ^ ": no other key item on the list's top two rows")

let toggle_at_cursor name =
  M.press Wire.A;
  register_in_menu name

(* No reader reads the SELECT tag beside a registered item, so a lone toggle
   would deselect an item already registered. Toggling another key item first
   leaves none or that one registered, never this one; the second toggle then
   registers this one. The other is the Key Items pocket's top row, or the
   second row when the top is this item. *)
let register ~log item =
  if Bag_items.pocket_of_item item <> Key_items then
    M.fail ~repeats:true "not_key_item"
      (item ^ " is not a key item: only key items register on SELECT");
  Bag_items.open_pocket_top Key_items;
  let other = to_other item in
  toggle_at_cursor other;
  Bag_items.to_top ();
  Bag_items.select item;
  toggle_at_cursor item;
  log (Printf.sprintf "Registered %s on SELECT (%s toggled first)." item other);
  M.close "the bag" Bag_screen.bag_open;
  M.await_fade_in ~code:"not_closed" "the overworld after the bag";
  M.settle_closed ~label:"register item" ~log

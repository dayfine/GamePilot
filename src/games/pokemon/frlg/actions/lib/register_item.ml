open Frlg_readers
module M = Menu_input

let register_row = 1
let list_shown m = Bag_screen.pocket m <> None

let register_in_menu item =
  Bag_items.choose_in_item_menu item register_row;
  ignore
    (M.await_screen ~code:"no_bag" "the list after REGISTER" list_shown
      : Effects.measurements)

let register ~log item =
  if Bag_items.pocket_of_item item <> Key_items then
    M.fail ~repeats:true "not_key_item"
      (item ^ " is not a key item: only key items register on SELECT");
  Bag_items.open_to_item item;
  M.press Wire.A;
  register_in_menu item;
  log (Printf.sprintf "Registered %s on SELECT (toggled)." item);
  M.close "the bag" Bag_screen.bag_open;
  M.await_fade_in ~code:"not_closed" "the overworld after the bag";
  M.settle_closed ~label:"register item" ~log

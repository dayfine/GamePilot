open Frlg_readers
module M = Menu_input
module J = Json_field

let ( let* ) = Result.bind

type t = { item : string; quantity : int; keep : int }

let of_args ~where args =
  let* item = J.string ~where "item" args in
  let* quantity = J.int ~where "quantity" args in
  let* keep =
    match J.find "keep" args with
    | None -> Ok 0
    | Some _ -> J.int ~where "keep" args
  in
  if quantity < 1 || quantity > Mart_plan.max_quantity then
    J.error "%squantity is %d, not 1..%d" where quantity Mart_plan.max_quantity
  else if keep < 0 then J.error "%skeep is %d, not at least 0" where keep
  else Ok { item; quantity; keep }

let to_sell ~count t = max 0 (min t.quantity (count - t.keep))

let describe t =
  Printf.sprintf "sell up to %d %s, keep %d" t.quantity t.item t.keep

(* SELL is the clerk's menu's second row, under BUY. *)
let sell_row = 1
let bag_back m = Bag_screen.bag_open m && not (Dialog.dialog_up m)

let read_count item =
  Bag_items.to_top ();
  match Bag_items.count_in_pocket item with
  | Some n -> n
  | None -> M.fail "mart_sell_unread" ("the count of " ^ item)

let to_bag () =
  M.press Wire.A ~cooldown_ms:Mart.clerk_menu_wait_ms;
  ignore
    (M.await_screen ~code:"mart_no_clerk" "the clerk's menu" Dialog.dialog_up);
  M.taps Wire.Down sell_row;
  M.press Wire.A ~cooldown_ms:Mart.clerk_menu_wait_ms;
  ignore (M.await_screen ~code:"mart_no_bag" "the bag" Bag_screen.bag_open)

let sell_selected item n =
  Mart.quantity_and_confirm ~back:bag_back ~back_name:"the bag" item n

let sell ~log t =
  Bag_items.pocket_top (Bag_items.pocket_of_item t.item);
  let count = read_count t.item in
  let n = to_sell ~count t in
  log (Printf.sprintf "Mart: %d %s in the bag, selling %d." count t.item n);
  if n > 0 then (
    Bag_items.to_top ();
    Bag_items.select t.item;
    sell_selected t.item n;
    let after = read_count t.item in
    if after <> count - n then
      M.fail "mart_not_sold"
        (Printf.sprintf "%s: %d left, not %d" t.item after (count - n));
    log (Printf.sprintf "Mart: sold %d %s, %d left." n t.item after))

let sell_at_clerk ~log t =
  to_bag ();
  sell ~log t;
  M.close "the bag" Bag_screen.bag_open;
  M.close "the clerk's menu" Dialog.dialog_up;
  M.settle_back ~label:"leave the Mart" ~log

let apply_options options t =
  let pick what default =
    Option.value ~default (Run_options.int options (what ^ "-" ^ t.item))
  in
  { t with quantity = pick "sell" t.quantity; keep = pick "keep" t.keep }

let run ~log t =
  log ("Mart: " ^ describe t ^ ".");
  if t.quantity = 0 then log "Mart: nothing to sell; the clerk is not asked."
  else sell_at_clerk ~log t

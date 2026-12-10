let list_rows = 10
let buy_id = "sv.mart.clerk_buy"
let sell_id = "sv.mart.clerk_sell"
let footer_id = "sv.mart.list_footer"
let bar_id = "sv.mart.list_bar"
let row_id i = Printf.sprintf "sv.mart.list_row%d" i

(* The menu's rows right of their text: "I'd like to buy" (about (255, 208,
   0)) and "I'd like to sell" (about (231, 236, 236)) 80 lower. *)
let buy_row : Switch.Native_box.t = { x = 1660; y = 545; w = 70; h = 30 }
let menu_step = 80

(* The list: its footer's blue bar (about (9, 88, 161)), the "Shop Inventory"
   bar's dark blue (about (27, 49, 74)), and a strip of each row between the
   item's name and its price, yellow (about (250, 198, 0)) on the cursor's. *)
let footer : Switch.Native_box.t = { x = 100; y = 1025; w = 1200; h = 40 }
let bar : Switch.Native_box.t = { x = 450; y = 100; w = 850; h = 40 }
let top_row : Switch.Native_box.t = { x = 510; y = 207; w = 180; h = 24 }
let row_step = 80

let boxes =
  (buy_id, buy_row)
  :: (sell_id, Switch.Native_box.shifted ~dy:menu_step buy_row)
  :: (footer_id, footer) :: (bar_id, bar)
  :: List.init list_rows (fun i ->
         (row_id i, Switch.Native_box.shifted ~dy:(i * row_step) top_row))

let probes ~picture =
  List.concat_map
    (fun (id, box) -> Switch.Box_color.probe ~picture ~id box)
    boxes

(* The footer's channel shares, (9, 88, 161) over their sum; channel shifts
   of 12 move them by 0.05. *)
let footer_ratio : Wire.rgb = { r = 0.035; g = 0.341; b = 0.624 }
let footer_max_distance = 0.1
let flat = 10.
let max_spread = 30.
let spread (s : Switch.Solid_color.stats) = Switch.Solid_color.sum s.stddev

let footer_blue =
  Switch.Box_color.is_solid ~ratio:footer_ratio
    ~max_distance:footer_max_distance ~max_stddev_sum:flat

let dark s = Menu_colors.dark_blue s && spread s <= max_spread
let lit s = Menu_colors.yellow s && spread s <= max_spread
let holds m id test = Switch.Solid_color.holds m id test

let list_row m =
  if holds m footer_id footer_blue && holds m bar_id dark then
    match
      List.filter (fun i -> holds m (row_id i) lit) (List.init list_rows Fun.id)
    with
    | [ i ] -> Some i
    | _ -> None
  else None

(* The list's pay prompt lights the same rows. *)
let clerk_on_buy m =
  holds m buy_id lit
  && holds m sell_id Menu_colors.light_grey
  && Option.is_none (list_row m)

module PB = Switch.Picture_box
module SC = Switch.Solid_color

type pocket =
  | Medicine
  | Poke_balls
  | Battle_items
  | Berries
  | Items
  | Tms
  | Treasures
  | Key_items

type bag_header_spec = {
  id : string;
  box : Wire.box;
  min_green : float;
  min_green_lead_r : float;
  min_green_lead_b : float;
  max_stddev_sum : float;
}

type mart_limits = {
  pocket_count : int;
  half_pockets : int;
  min_qty : int;
  max_qty : int;
  ten_step : int;
  overshoot_threshold : int;
}

let limits : mart_limits =
  {
    pocket_count = 8;
    half_pockets = 4;
    min_qty = 1;
    max_qty = 99;
    ten_step = 10;
    overshoot_threshold = 6;
  }

let bag_header : bag_header_spec =
  {
    id = "bdsp_bag_header";
    box = { x = 0.62; y = 0.03; w = 0.30; h = 0.04 };
    min_green = 140.;
    min_green_lead_r = 30.;
    min_green_lead_b = 15.;
    max_stddev_sum = 120.;
  }

let pocket_index = function
  | Medicine -> 0
  | Poke_balls -> 1
  | Battle_items -> 2
  | Berries -> 3
  | Items -> 4
  | Tms -> 5
  | Treasures -> 6
  | Key_items -> 7

let pocket_steps ~from ~to_ =
  let n = limits.pocket_count in
  let diff = (pocket_index to_ - pocket_index from + n) mod n in
  if diff = 0 then `Stay
  else if diff <= limits.half_pockets then `Right diff
  else `Left (n - diff)

let mart_quantity_steps ~target_qty =
  let qty = max limits.min_qty (min limits.max_qty target_qty) in
  let delta = qty - limits.min_qty in
  let tens = delta / limits.ten_step in
  let rem = delta mod limits.ten_step in
  let can_overshoot =
    limits.min_qty + ((tens + 1) * limits.ten_step) <= limits.max_qty
  in
  if rem >= limits.overshoot_threshold && can_overshoot then
    let downs = limits.ten_step - rem in
    [ `Right (tens + 1); `Down downs ]
  else
    let rights = if tens > 0 then [ `Right tens ] else [] in
    let ups = if rem > 0 then [ `Up rem ] else [] in
    rights @ ups

let bag_open_probes ~picture =
  match PB.clipped ~picture bag_header.box with
  | Some box ->
      [ Wire.color_stats_probe ~id:bag_header.id ~box ~delivery:Every ]
  | None -> []

let bag_open (m : Effects.measurements) =
  match SC.stats m bag_header.id with
  | None -> false
  | Some s ->
      let mean = s.mean in
      mean.g >= bag_header.min_green
      && mean.g -. mean.r >= bag_header.min_green_lead_r
      && mean.g -. mean.b >= bag_header.min_green_lead_b
      && SC.sum s.stddev <= bag_header.max_stddev_sum

let medicine_target_white = "bdsp_medicine_target_white"
let medicine_target_border = "bdsp_medicine_target_border"

(* How far blue may fall below red and green in the prompt's white. The prompt
   is neutral white (253, 253, 253 on console A); the item description it
   covers is cream (255, 255, 234), blue 21 below. A neutral test rather than
   a floor on blue keeps the prompt through a dimmer capture card (x0.9, blue
   228) and a blue channel 12 lower (gap 12, 2 left). *)
let medicine_white_max_cream = 14.

(* NOTE: the gap is 21 and the shifts allow 12 either way, so a capture card
   adding 12 to blue alone would read the cream description as the prompt
   (the confirming A would then come one screen early).
   TODO(test): capture the item list and the item's Use submenu on the
   console (the frames just before the prompt) as negative fixtures; the 21
   comes from the synthetic frame in test_battle_catch_steps. Also a
   full-size capture of the prompt: images/battle/medicine-target-prompt.png
   is an 860x483 screenshot. *)
let medicine_border_min_contrast = 60.

(* The recipient prompt covers the item description below the medicine list.
   Sample the blank right side and the bottom edge across languages. *)
let medicine_target_boxes : (string * Wire.box) list =
  [
    (medicine_target_white, { x = 0.70; y = 0.84; w = 0.19; h = 0.06 });
    (medicine_target_border, { x = 0.45; y = 0.92; w = 0.46; h = 0.006 });
  ]

let medicine_target_probes ~picture =
  List.filter_map
    (fun (id, box) ->
      Option.map
        (fun box -> Wire.color_stats_probe ~id ~box ~delivery:Every)
        (PB.clipped ~picture box))
    medicine_target_boxes

let medicine_target_shown m =
  match
    (SC.stats m medicine_target_white, SC.stats m medicine_target_border)
  with
  | Some white, Some border ->
      SC.is_white white
      && white.mean.b
         >= Float.max white.mean.r white.mean.g -. medicine_white_max_cream
      && SC.sum border.stddev >= medicine_border_min_contrast
  | _ -> false

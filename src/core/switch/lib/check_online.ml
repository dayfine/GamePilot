open Solid_color

let box_top_id = "check_online.box_top"
let box_mid_id = "check_online.box_mid"
let top_id = "check_online.top"
let left_id = "check_online.left"
let bottom_solid_id = "check_online.bottom_solid"
let bottom_buttons_id = "check_online.bottom_buttons"

let frame_boxes : (string * Wire.box) list =
  [
    (box_top_id, { x = 0.25; y = 0.32; w = 0.50; h = 0.02 });
    (box_mid_id, { x = 0.25; y = 0.57; w = 0.50; h = 0.02 });
    (top_id, { x = 0.10; y = 0.15; w = 0.80; h = 0.03 });
    (left_id, { x = 0.08; y = 0.25; w = 0.10; h = 0.38 });
    (bottom_solid_id, { x = 0.10; y = 0.84; w = 0.80; h = 0.04 });
    (bottom_buttons_id, { x = 0.70; y = 0.92; w = 0.28; h = 0.05 });
  ]

let probes ~picture =
  List.filter_map
    (fun (id, frame_box) ->
      Option.map
        (fun box -> Wire.color_stats_probe ~id ~box ~delivery:Every)
        (Picture_box.clipped ~picture frame_box))
    frame_boxes

type limits = {
  dark_below_sum : float;
  white_above_sum : float;
  max_flat_stddev : float;
  max_same_color : float;
  min_detail_stddev : float;
  dark_background_max_sum : float;
  white_background_min_sum : float;
  white_background_max_sum : float;
}

(* Headroom on the two dialog captures, shifted too (test_home_screen):
   the dialog's strips sum to 246 at most against 300, their stddevs 0 against
   10; HOME's background behind it sums to 125 at most against 150 (a lit
   HOME's reads 153), its stddev 0 against 10; the left box's stddev 51 and the
   buttons' 53 at least against 30. The nearest other screen, the dimmed HOME,
   fails on its top strip's stddev: 58 against 10. *)
let lim =
  {
    dark_below_sum = 300.;
    white_above_sum = 500.;
    max_flat_stddev = 10.;
    max_same_color = 10.;
    min_detail_stddev = 30.;
    dark_background_max_sum = 150.;
    white_background_min_sum = 100.;
    white_background_max_sum = 300.;
  }

let theme box_top =
  let total = sum box_top.mean in
  if total < lim.dark_below_sum then Some false
  else if total > lim.white_above_sum then Some true
  else None

let flat s = sum s.stddev <= lim.max_flat_stddev
let detailed s = sum s.stddev >= lim.min_detail_stddev

(* Differs from the fork: on the dark theme the HOME behind the dialog must be
   dark and flat (150 at most), where the fork's is_grey(0, 100) fails it once
   the colours shift by a tenth (it reads 96 unshifted). *)
let background ~white s =
  if white then
    is_grey ~min_sum:lim.white_background_min_sum
      ~max_sum:lim.white_background_max_sum s
  else sum s.mean <= lim.dark_background_max_sum && flat s

(* CheckOnlineDetector::detect, in its order. *)
let dialog ~box_top ~box_mid ~top ~left ~bottom_solid ~bottom_buttons =
  match theme box_top with
  | None -> false
  | Some white ->
      flat box_top && flat box_mid
      && distance box_top.mean box_mid.mean <= lim.max_same_color
      && detailed left
      && distance top.mean bottom_solid.mean <= lim.max_same_color
      && background ~white top
      && background ~white bottom_solid
      && detailed bottom_buttons

let shown m =
  match List.map (fun (id, _) -> stats m id) frame_boxes with
  | [
   Some box_top;
   Some box_mid;
   Some top;
   Some left;
   Some bottom_solid;
   Some bottom_buttons;
  ] ->
      dialog ~box_top ~box_mid ~top ~left ~bottom_solid ~bottom_buttons
  | _ -> false

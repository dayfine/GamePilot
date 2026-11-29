type foe_status = Healthy | Asleep | Paralyzed | Other_status

type hp_bar_layout = {
  prefix : string;
  x : float;
  y : float;
  w : float;
  h : float;
  segments : int;
}

type hp_thresholds = {
  min_chroma : float;
  min_brightness : float;
  max_stddev_sum : float;
}

type status_thresholds = {
  healthy_min_sum : float;
  healthy_max_chroma : float;
  healthy_max_b_share : float;
  sleep_min_sum : float;
  sleep_max_sum : float;
  sleep_max_chroma : float;
  par_min_chroma : float;
  par_max_rg_gap : float;
  par_max_b_share : float;
}

(* GBA 240x160 singles healthbox coordinates (pokefirered battle_interface.c):
   foe 48px HP bar at x 52..100, y 33..36; player 48px HP bar at x 176..224,
   y 90..93; foe 20x8 status icon at x 16..36, y 31..39. *)
let foe_bar : hp_bar_layout =
  {
    prefix = "battle.hud.foe_hp.";
    x = 52.;
    y = 33.;
    w = 48.;
    h = 3.;
    segments = 12;
  }

let player_bar : hp_bar_layout =
  {
    prefix = "battle.hud.player_hp.";
    x = 176.;
    y = 90.;
    w = 48.;
    h = 3.;
    segments = 12;
  }

let status_probe_id = "battle.hud.foe_status"
let status_box = Game_pixels.box { x = 16.; y = 31.; w = 20.; h = 8. }

(* Filled HP segments on Switch 1080p scaling clip 1px of the bar border,
   giving stddev sums up to ~216 on the rightmost segment while chroma stays
   55..150 (vs < 25 on empty grey segments). *)
let hp_thresh : hp_thresholds =
  { min_chroma = 35.; min_brightness = 115.; max_stddev_sum = 250. }

(* On Switch 1080p, the 20x8 status probe (x 16..36, y 31..39) includes the
   grey SLP badge with white letters plus cream border (caught sum ~603.6,
   ch ~36.2; uncaught sum ~628.5, ch ~29.1), while Healthy reads sum ~650.5
   for caught species and ~746.5 for uncaught species. The cream is
   yellowish (blue share 0.30 on mGBA, 0.317 on Switch's uncaught box), the
   FRZ badge's mix bluish (0.349 on mGBA, sum 647 and chroma 24 like the cream
   otherwise), so Healthy caps blue at their midpoint.

   The yellow PAR badge fills the probe's right 16 columns (x 20..44 in
   pokefirered), the box's cream its left 4: on mGBA it reads (224.7, 224.5,
   132.1), red and green shares 0.387 each, blue 0.227, chroma 92.5
   (fixtures/status.mgba.probes.jsonl, the badge drawn by
   dev/reader_fixtures/frlg_status_badge.py). Yellow is red and green alike
   with little blue: no other badge has both (PSN and BRN differ in red and
   green by 0.07 and more, FRZ and SLP and the cream are 0.30 blue and more).
   Shifted frames read chroma 80.6, blue 0.243 and red-green gap 0.021 at
   worst (test_status_readers.ml). *)
let status_thresh : status_thresholds =
  {
    healthy_min_sum = 640.;
    healthy_max_chroma = 65.;
    healthy_max_b_share = 0.333;
    sleep_min_sum = 260.;
    sleep_max_sum = 638.;
    sleep_max_chroma = 42.;
    par_min_chroma = 60.;
    par_max_rg_gap = 0.04;
    par_max_b_share = 0.27;
  }

let seg_id bar idx = Printf.sprintf "%s%d" bar.prefix idx

let segment_probe bar seg_w idx =
  let x = bar.x +. (float_of_int idx *. seg_w) in
  let box = Game_pixels.box { x; y = bar.y; w = seg_w; h = bar.h } in
  Solid_color.probe ~id:(seg_id bar idx) box

let bar_probes bar =
  let seg_w = bar.w /. float_of_int bar.segments in
  List.init bar.segments (segment_probe bar seg_w)

let probes =
  bar_probes foe_bar @ bar_probes player_bar
  @ [ Solid_color.probe ~id:status_probe_id status_box ]

let rgb_chroma (c : Wire.rgb) =
  let max_c = Float.max c.r (Float.max c.g c.b) in
  let min_c = Float.min c.r (Float.min c.g c.b) in
  (max_c, max_c -. min_c)

let is_filled_hp_segment (s : Solid_color.stats) =
  let max_c, chroma = rgb_chroma s.mean in
  chroma >= hp_thresh.min_chroma
  && max_c >= hp_thresh.min_brightness
  && Solid_color.sum s.stddev <= hp_thresh.max_stddev_sum

let read_hp_bar m bar =
  let rec loop idx seen filled =
    if idx >= bar.segments then
      if seen = 0 then None
      else Some (float_of_int filled /. float_of_int bar.segments)
    else
      match Solid_color.read m (seg_id bar idx) with
      | None -> loop (idx + 1) seen filled
      | Some s ->
          let filled = if is_filled_hp_segment s then filled + 1 else filled in
          loop (idx + 1) (seen + 1) filled
  in
  loop 0 0 0

let foe_hp_ratio m =
  if Battle_screen.foe_box m then read_hp_bar m foe_bar else None

let player_hp_ratio m =
  if Battle_screen.player_box m then read_hp_bar m player_bar else None

type par_margins = { chroma : float; blue_share : float; red_green_gap : float }

let par_min_chroma = status_thresh.par_min_chroma
let par_max_blue_share = status_thresh.par_max_b_share
let par_max_red_green_gap = status_thresh.par_max_rg_gap

let par_margins_of (mean : Wire.rgb) ~avg_sum =
  let _, chroma = rgb_chroma mean in
  {
    chroma;
    blue_share = mean.b /. avg_sum;
    red_green_gap = Float.abs (mean.r -. mean.g) /. avg_sum;
  }

let is_paralyzed (mean : Wire.rgb) ~avg_sum =
  avg_sum > 0.
  &&
  let p = par_margins_of mean ~avg_sum in
  p.chroma >= par_min_chroma
  && p.red_green_gap <= par_max_red_green_gap
  && p.blue_share <= par_max_blue_share

let classify_status_stats (s : Solid_color.stats) =
  let avg_sum = Solid_color.sum s.mean in
  let _, chroma = rgb_chroma s.mean in
  if
    avg_sum >= status_thresh.healthy_min_sum
    && chroma <= status_thresh.healthy_max_chroma
    && s.mean.b /. avg_sum <= status_thresh.healthy_max_b_share
  then Healthy
  else if
    avg_sum >= status_thresh.sleep_min_sum
    && avg_sum <= status_thresh.sleep_max_sum
    && chroma <= status_thresh.sleep_max_chroma
  then Asleep
  else if is_paralyzed s.mean ~avg_sum then Paralyzed
  else Other_status

let foe_status m =
  if not (Battle_screen.foe_box m) then None
  else Option.map classify_status_stats (Solid_color.read m status_probe_id)

let par_margins m =
  if not (Battle_screen.foe_box m) then None
  else
    Option.bind (Solid_color.read m status_probe_id) (fun s ->
        let avg_sum = Solid_color.sum s.mean in
        if avg_sum > 0. then Some (par_margins_of s.mean ~avg_sum) else None)

let foe_asleep m = Option.map (fun st -> st = Asleep) (foe_status m)

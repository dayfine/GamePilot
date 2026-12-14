type foe_status = Healthy | Asleep | Paralyzed | Other_status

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
let foe_bar : Hp_bar.layout =
  {
    prefix = "battle.hud.foe_hp.";
    x = 52.;
    y = 33.;
    w = 48.;
    h = 3.;
    segments = 12;
  }

let player_bar : Hp_bar.layout =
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
let player_status_probe_id = "battle.hud.player_status"

(* Our badge sits under the HP label, rows 96..103: a Switch frame with Haunter
   paralysed reads (221, 222, 104) there, a healthy one cream (255, 255, 215);
   rows 88..96 read cream with either. *)
let player_status_box = Game_pixels.box { x = 140.; y = 96.; w = 20.; h = 7. }

(* The 20x8 status probe (x 16..36, y 31..39) holds the badge and the box's
   cream border. *)
let status_thresh : status_thresholds =
  {
    (* Healthy (cream) reads sum ~650 caught, ~746 uncaught on Switch. *)
    healthy_min_sum = 640.;
    healthy_max_chroma = 65.;
    (* The cream is yellowish (blue share 0.30-0.317), the FRZ badge bluish
       (0.349); Healthy caps blue at their midpoint. *)
    healthy_max_b_share = 0.333;
    (* Grey SLP with white letters reads sum ~604-629, chroma ~29-36. *)
    sleep_min_sum = 260.;
    sleep_max_sum = 638.;
    sleep_max_chroma = 42.;
    (* PAR's yellow is red and green alike with little blue, which no other
       badge has; shifted frames read chroma 80.6, gap 0.021, blue 0.243 at
       worst. *)
    par_min_chroma = 60.;
    par_max_rg_gap = 0.04;
    par_max_b_share = 0.27;
  }

let probes =
  Hp_bar.probes foe_bar @ Hp_bar.probes player_bar
  @ [
      Solid_color.probe ~id:status_probe_id status_box;
      Solid_color.probe ~id:player_status_probe_id player_status_box;
    ]

let foe_hp_ratio m =
  if Battle_screen.foe_box m then Hp_bar.ratio m foe_bar else None

let player_hp_ratio m =
  if Battle_screen.player_box m then Hp_bar.ratio m player_bar else None

type par_margins = { chroma : float; blue_share : float; red_green_gap : float }

let par_min_chroma = status_thresh.par_min_chroma
let par_max_blue_share = status_thresh.par_max_b_share
let par_max_red_green_gap = status_thresh.par_max_rg_gap

let par_margins_of (mean : Wire.rgb) ~avg_sum =
  let _, chroma = Hp_bar.rgb_chroma mean in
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
  let _, chroma = Hp_bar.rgb_chroma s.mean in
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

let margins_at ~box_shows probe_id m =
  if not box_shows then None
  else
    Option.bind (Solid_color.read m probe_id) (fun s ->
        let avg_sum = Solid_color.sum s.mean in
        if avg_sum > 0. then Some (par_margins_of s.mean ~avg_sum) else None)

let par_margins m =
  margins_at ~box_shows:(Battle_screen.foe_box m) status_probe_id m

let player_par_margins m =
  margins_at ~box_shows:(Battle_screen.player_box m) player_status_probe_id m

let foe_asleep m = Option.map (fun st -> st = Asleep) (foe_status m)

let player_status m =
  if not (Battle_screen.player_box m) then None
  else
    Option.map classify_status_stats (Solid_color.read m player_status_probe_id)

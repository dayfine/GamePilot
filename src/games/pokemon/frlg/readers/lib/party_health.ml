type status = Healthy | Statused
type status_margins = { red_share : float; blue_share : float }

type member_health = {
  slot : int;
  hp_ratio : float option;
  status : status option;
}

let slots = 6
let segments = 12

(* Healthy party plates (blue/cyan with white Lv text) stay at red <= 0.313 and
   blue >= 0.348 across all 9 colour shifts; PSN, PAR, BRN, SLP and FNT badges
   cross at least one side (SLP worst: red 0.330, blue 0.325). *)
let healthy_max_red_share = 0.322
let healthy_min_blue_share = 0.337
let status_id slot = Printf.sprintf "party.status.%d" slot

type layout = {
  lead_hp_x : float;
  lead_hp_y : float;
  right_hp_x : float;
  right_hp_y : float;
  lead_status_x : float;
  lead_status_y : float;
  right_status_x : float;
  right_status_y : float;
  row_step : float;
  bar_w : float;
  bar_h : float;
  badge_w : float;
  badge_h : float;
}

(* GBA 240x160 single party layout (pokefirered party_menu.h). *)
let layout : layout =
  {
    lead_hp_x = 32.;
    lead_hp_y = 59.;
    right_hp_x = 184.;
    right_hp_y = 18.;
    lead_status_x = 46.;
    lead_status_y = 48.;
    right_status_x = 134.;
    right_status_y = 23.;
    row_step = 24.;
    bar_w = 48.;
    bar_h = 3.;
    badge_w = 20.;
    badge_h = 8.;
  }

let hp_origin slot =
  if slot = 1 then (layout.lead_hp_x, layout.lead_hp_y)
  else
    ( layout.right_hp_x,
      layout.right_hp_y +. (layout.row_step *. float_of_int (slot - 2)) )

let status_box slot =
  let x, y =
    if slot = 1 then (layout.lead_status_x, layout.lead_status_y)
    else
      ( layout.right_status_x,
        layout.right_status_y +. (layout.row_step *. float_of_int (slot - 2)) )
  in
  Game_pixels.box { x; y; w = layout.badge_w; h = layout.badge_h }

let hp_bar slot : Hp_bar.layout =
  let x, y = hp_origin slot in
  {
    prefix = Printf.sprintf "party.hp.%d." slot;
    x;
    y;
    w = layout.bar_w;
    h = layout.bar_h;
    segments;
  }

let slot_probes slot =
  Solid_color.probe ~id:(status_id slot) (status_box slot)
  :: Hp_bar.probes (hp_bar slot)

let all_slots = List.init slots (fun i -> i + 1)
let probes = List.concat_map slot_probes all_slots

let valid_slot m slot =
  slot >= 1 && slot <= slots && Party_menu.party_menu m
  && not (Party_menu.slot_empty m slot)

let hp_ratio m slot =
  if valid_slot m slot then Hp_bar.ratio m (hp_bar slot) else None

let margins_of (s : Solid_color.stats) =
  let avg_sum = Solid_color.sum s.mean in
  if avg_sum <= 0. then None
  else
    Some { red_share = s.mean.r /. avg_sum; blue_share = s.mean.b /. avg_sum }

let status_margins m slot =
  if not (valid_slot m slot) then None
  else Option.bind (Solid_color.read m (status_id slot)) margins_of

let classify (mg : status_margins) =
  if
    mg.red_share <= healthy_max_red_share
    && mg.blue_share >= healthy_min_blue_share
  then Healthy
  else Statused

let status m slot = Option.map classify (status_margins m slot)

let read_all m =
  if not (Party_menu.party_menu m) then []
  else
    List.init (Party_menu.members m) (fun i ->
        let slot = i + 1 in
        { slot; hp_ratio = hp_ratio m slot; status = status m slot })

(* Boxes are fractions of the game picture (the Switch's nso-gba viewport). *)

type cursor = Slot of int | Cancel

type screen =
  | Trade_table of cursor option
  | Action_menu
  | Confirm
  | Scene_text
  | Evolution
  | Dialog_prompt of { advance_arrow : bool; yes_no : bool option }
  | Black_fade
  | Other

let tag_left_id = "trade_center.tag_left"
let tag_right_id = "trade_center.tag_right"
let action_box_id = "trade_center.action_box"
let yes_no_box_id = "trade_center.yes_no_box"
let cancel_probe_id = "trade_center.cancel"
let scene_box_id = "trade_center.scene_box"
let slot_probe_id slot = Printf.sprintf "trade_center.slot%d" slot
let bar_w = 0.19
let bar_h = 0.036
let left_col_x = 0.036
let right_col_x = 0.268
let top_row_y = 0.303
let row_step = 0.251

let slot_box slot : Wire.box =
  let i = slot - 1 in
  {
    x = (if i mod 2 = 0 then left_col_x else right_col_x);
    y = top_row_y +. (float_of_int (i / 2) *. row_step);
    w = bar_w;
    h = bar_h;
  }

let slots = List.init 6 (fun i -> i + 1)

let own_boxes : (string * Wire.box) list =
  [
    (tag_left_id, Wire.{ x = 0.221; y = 0.044; w = 0.048; h = 0.026 });
    (tag_right_id, Wire.{ x = 0.721; y = 0.044; w = 0.048; h = 0.026 });
    (action_box_id, Wire.{ x = 0.954; y = 0.832; w = 0.019; h = 0.029 });
    (yes_no_box_id, Wire.{ x = 0.885; y = 0.731; w = 0.019; h = 0.02 });
    (cancel_probe_id, Wire.{ x = 0.8365; y = 0.933; w = 0.019; h = 0.029 });
    (scene_box_id, Wire.{ x = 0.0385; y = 0.809; w = 0.0115; h = 0.029 });
  ]
  @ List.map (fun s -> (slot_probe_id s, slot_box s)) slots

let dedup_probes specs =
  let seen = Hashtbl.create (List.length specs) in
  List.filter
    (fun (p : Wire.probe_spec) ->
      if Hashtbl.mem seen p.id then false
      else (
        Hashtbl.add seen p.id ();
        true))
    specs

let probes =
  dedup_probes
    (List.map (fun (id, b) -> Solid_color.probe ~id b) own_boxes
    @ Screen_facts.probes @ Dialog.probes @ Dialog.yes_no_probes
    @ Dark_corners.probes @ Battle_screen.probes @ Battle_text_arrow.probes
    @ Battle_yes_no.probes)

type thresholds = {
  tag_min_r : float;
  tag_min_g : float;
  tag_max_g : float;
  tag_max_b : float;
  bar_min_tint : float;
  cancel_min_r : float;
  cancel_min_g : float;
  white_min : float;
  white_max_tint : float;
  scene_max_r : float;
  scene_min_g : float;
  scene_max_g : float;
  scene_min_b : float;
  scene_max_b : float;
}

(* The name tags' orange is about (226, 170, 89); a chosen slot's name bar
   about (255, 97, 13), the others the panel's blue (60, 63, 198). A ten-letter
   name covers its whole bar, but its white and grey letters have no tint: the
   bar's mean red less blue is above 65 chosen, below -20 not. CANCEL's middle
   is about (219, 179, 73) chosen, (200, 128, 58) not; the windows' white has
   no tint (the cream walls are yellow, the panel blue); the scenes' text box
   is about (39, 91, 119). *)
let cfg =
  {
    tag_min_r = 190.;
    tag_min_g = 120.;
    tag_max_g = 210.;
    tag_max_b = 130.;
    bar_min_tint = 20.;
    cancel_min_r = 170.;
    cancel_min_g = 152.;
    white_min = 215.;
    white_max_tint = 15.;
    scene_max_r = 75.;
    scene_min_g = 65.;
    scene_max_g = 120.;
    scene_min_b = 95.;
    scene_max_b = 150.;
  }

let is_tag (s : Solid_color.stats) =
  s.mean.r >= cfg.tag_min_r && s.mean.g >= cfg.tag_min_g
  && s.mean.g <= cfg.tag_max_g && s.mean.b <= cfg.tag_max_b

let is_chosen_bar (s : Solid_color.stats) =
  s.mean.r -. s.mean.b >= cfg.bar_min_tint

let is_chosen_cancel (s : Solid_color.stats) =
  s.mean.r >= cfg.cancel_min_r && s.mean.g >= cfg.cancel_min_g

let is_white (s : Solid_color.stats) =
  let { Wire.r; g; b } = s.mean in
  Float.min r (Float.min g b) >= cfg.white_min
  && Float.abs (r -. b) <= cfg.white_max_tint
  && Float.abs (g -. b) <= cfg.white_max_tint

let is_scene_box (s : Solid_color.stats) =
  s.mean.r <= cfg.scene_max_r
  && s.mean.g >= cfg.scene_min_g
  && s.mean.g <= cfg.scene_max_g
  && s.mean.b >= cfg.scene_min_b
  && s.mean.b <= cfg.scene_max_b

let trade_table_shows m =
  Solid_color.holds m tag_left_id is_tag
  && Solid_color.holds m tag_right_id is_tag

let chosen_slots m =
  List.filter
    (fun s -> Solid_color.holds m (slot_probe_id s) is_chosen_bar)
    slots

let highlighted_cursor m =
  if not (trade_table_shows m) then None
  else
    match chosen_slots m with
    | [ s ] -> Some (Slot s)
    | [] when Solid_color.holds m cancel_probe_id is_chosen_cancel ->
        Some Cancel
    | _ -> None

let action_menu_shows m =
  trade_table_shows m && Solid_color.holds m action_box_id is_white

let confirm_shows m =
  trade_table_shows m
  && (not (action_menu_shows m))
  && Solid_color.holds m yes_no_box_id is_white

let scene_text_shows m =
  (not (trade_table_shows m)) && Solid_color.holds m scene_box_id is_scene_box

let evolution_shows m = Evolution_screen.evolution_shows m

let is_black_fade m =
  (not (Dark_corners.dark_corners m))
  &&
  match Solid_color.read m Screen_facts.fade_id with
  | Some { mean; stddev } ->
      Screen_state.Fade.of_color_stats ~mean ~stddev = Screen_state.Fade.Black
  | None -> false

let dialog m =
  Dialog_prompt
    {
      advance_arrow = Dialog.advance_arrow m;
      yes_no =
        (if Dialog.selection_dialog m then Dialog.yes_no_cursor m else None);
    }

let classify m =
  if is_black_fade m then Black_fade
  else if trade_table_shows m then
    if action_menu_shows m then Action_menu
    else if confirm_shows m then Confirm
    else Trade_table (highlighted_cursor m)
  else if evolution_shows m then Evolution
  else if scene_text_shows m then Scene_text
  else if Dialog.selection_dialog m || Dialog.dialog_up m then dialog m
  else Other

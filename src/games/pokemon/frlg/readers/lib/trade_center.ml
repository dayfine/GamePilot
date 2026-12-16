type action_choice = Summary | Trade
type cursor = Slot of int | Cancel

type screen =
  | Trade_table of cursor option
  | Action_menu of action_choice option
  | Confirm_yes_no of bool option
  | Evolution
  | Dialog_prompt of { advance_arrow : bool; yes_no : bool option }
  | Black_fade
  | Other

type thresholds = {
  header_ratio : Wire.rgb;
  header_max_distance : float;
  header_max_stddev_sum : float;
  header_min_sum : float;
  highlight_min_sum : float;
  highlight_min_rb_excess : float;
  highlight_min_lead : float;
  action_white_min_blue : float;
}

let cfg =
  {
    header_ratio = { Wire.r = 0.11; g = 0.32; b = 0.57 };
    header_max_distance = 0.16;
    header_max_stddev_sum = 35.;
    header_min_sum = 180.;
    highlight_min_sum = 200.;
    highlight_min_rb_excess = 60.;
    highlight_min_lead = 25.;
    action_white_min_blue = 195.;
  }

let header_left_id = "trade_center.header_left"
let header_right_id = "trade_center.header_right"
let action_box_id = "trade_center.action_box"
let cancel_probe_id = "trade_center.cancel"
let slot_probe_id slot = Printf.sprintf "trade_center.slot%d" slot

let header_boxes : (string * Wire.box) list =
  [
    (header_left_id, { x = 0.04; y = 0.02; w = 0.36; h = 0.05 });
    (header_right_id, { x = 0.56; y = 0.02; w = 0.36; h = 0.05 });
    (action_box_id, { x = 0.90; y = 0.62; w = 0.02; h = 0.24 });
  ]

(* Left-hand 2-column x 3-row party grid slots 1..6 and bottom-right CANCEL. *)
let cursor_boxes : (cursor * string * Wire.box) list =
  [
    (Slot 1, slot_probe_id 1, { x = 0.03; y = 0.17; w = 0.20; h = 0.025 });
    (Slot 2, slot_probe_id 2, { x = 0.25; y = 0.17; w = 0.20; h = 0.025 });
    (Slot 3, slot_probe_id 3, { x = 0.03; y = 0.38; w = 0.20; h = 0.025 });
    (Slot 4, slot_probe_id 4, { x = 0.25; y = 0.38; w = 0.20; h = 0.025 });
    (Slot 5, slot_probe_id 5, { x = 0.03; y = 0.59; w = 0.20; h = 0.025 });
    (Slot 6, slot_probe_id 6, { x = 0.25; y = 0.59; w = 0.20; h = 0.025 });
    (Cancel, cancel_probe_id, { x = 0.72; y = 0.84; w = 0.22; h = 0.03 });
  ]

let action_rows : Wire.box list =
  [
    { x = 0.66; y = 0.64; w = 0.035; h = 0.08 };
    { x = 0.66; y = 0.74; w = 0.035; h = 0.08 };
  ]

let action_cursor = Cursor_column.make ~prefix:"trade_center.action" action_rows

let dedup_probes specs =
  let seen = Hashtbl.create (List.length specs) in
  List.filter
    (fun (p : Wire.probe_spec) ->
      if Hashtbl.mem seen p.id then false
      else (
        Hashtbl.add seen p.id ();
        true))
    specs

let own_probes =
  List.map (fun (id, box) -> Solid_color.probe ~id box) header_boxes
  @ List.map (fun (_, id, box) -> Solid_color.probe ~id box) cursor_boxes
  @ Cursor_column.probes action_cursor

let probes =
  dedup_probes
    (own_probes @ Screen_facts.probes @ Dialog.yes_no_probes
   @ Battle_screen.probes @ Battle_text_arrow.probes @ Battle_yes_no.probes)

let is_header_blue (s : Solid_color.stats) =
  Solid_color.sum s.mean >= cfg.header_min_sum
  && Solid_color.is_solid ~ratio:cfg.header_ratio
       ~max_distance:cfg.header_max_distance
       ~max_stddev_sum:cfg.header_max_stddev_sum s

let trade_table_shows m =
  Solid_color.holds m header_left_id is_header_blue
  && Solid_color.holds m header_right_id is_header_blue

let highlight_score (s : Solid_color.stats) =
  let excess = s.mean.r -. s.mean.b in
  if
    Solid_color.sum s.mean >= cfg.highlight_min_sum
    && excess >= cfg.highlight_min_rb_excess
    && s.mean.r > s.mean.g
  then Some excess
  else None

let best_two scores =
  let step (best, second) (item, score) =
    match best with
    | None -> (Some (item, score), second)
    | Some (_, b_score) when score > b_score -> (Some (item, score), best)
    | Some _ -> (
        match second with
        | Some (_, s_score) when score <= s_score -> (best, second)
        | _ -> (best, Some (item, score)))
  in
  List.fold_left step (None, None) scores

let score_cursor m (cur, id, _) =
  match Solid_color.read m id with
  | None -> None
  | Some s -> Option.map (fun sc -> (cur, sc)) (highlight_score s)

let highlighted_cursor m =
  if not (trade_table_shows m) then None
  else
    let scored = List.filter_map (score_cursor m) cursor_boxes in
    match best_two scored with
    | Some (cur, _), None -> Some cur
    | Some (cur, top), Some (_, runner)
      when top -. runner >= cfg.highlight_min_lead ->
        Some cur
    | _ -> None

let action_box_white m =
  Solid_color.holds m action_box_id (fun s ->
      Solid_color.is_white s && s.mean.b >= cfg.action_white_min_blue)

let action_menu_shows m =
  trade_table_shows m && action_box_white m && not (Dialog.dialog_up m)

let action_menu_choice m =
  if not (action_menu_shows m) then None
  else
    match Cursor_column.row action_cursor m with
    | Some 0 -> Some Summary
    | Some 1 -> Some Trade
    | _ -> None

let confirm_yes_no m =
  if Dialog.selection_dialog m then Dialog.yes_no_cursor m else None

let evolution_shows m = Evolution_screen.evolution_shows m

let is_black_fade m =
  (not (Dark_corners.dark_corners m))
  &&
  match Solid_color.read m Screen_facts.fade_id with
  | Some { mean; stddev } ->
      Screen_state.Fade.of_color_stats ~mean ~stddev = Screen_state.Fade.Black
  | None -> false

let classify m =
  if is_black_fade m then Black_fade
  else if evolution_shows m then Evolution
  else if trade_table_shows m then
    if action_menu_shows m then Action_menu (action_menu_choice m)
    else if Dialog.selection_dialog m then
      Confirm_yes_no (Dialog.yes_no_cursor m)
    else Trade_table (highlighted_cursor m)
  else if Dialog.selection_dialog m then
    Dialog_prompt
      {
        advance_arrow = Dialog.advance_arrow m;
        yes_no = Dialog.yes_no_cursor m;
      }
  else if Dialog.dialog_up m then
    Dialog_prompt { advance_arrow = Dialog.advance_arrow m; yes_no = None }
  else Other

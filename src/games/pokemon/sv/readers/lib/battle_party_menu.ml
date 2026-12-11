let layout : Battle_slot_menu.layout =
  {
    id_prefix = "sv.battle_party_menu";
    slot_count = 6;
    box_x = 260;
    box_w = 80;
    box_h = 30;
    row_top_0 = 175;
    row_pitch = 124;
    navy_stddev_max = 30.;
    min_navy = 1;
    unread_rows_need_steady = false;
    require_slot_0 = false;
    dark_even_rows = false;
  }

let probes ~picture = Battle_slot_menu.probes layout ~picture
let row_id slot = Battle_slot_menu.id_of layout slot

(* The fork (SerialPrograms/Source/VideoGames/PokemonSV/Inference/Battles/
   PokemonSV_NormalBattleMenus.cpp, SwapMenuDetector) finds the list's
   gradient arrow and holds it for 250 ms; we read the rows' colours instead.
   The selected row's yellow carries almost no blue (0 to 15), where the
   shared yellow test allows up to 60. A battle court's yellow floor, seen
   while an opponent terastallizes, reads about (207, 189, 57) behind slot 4
   or 5 with a lit row beside it, so the list also wants blue at most 35. *)
let selected_b_max = 35.

(* A fire move's close-up can light a row's box in a yellow-to-orange
   gradient whose green varies at least 1.77 times as much as its red (limit
   1.4). The list's own selected row is solid (stddevs summing to about 13 once
   shown; limit 30) or carries a Pokémon's dark name, whose green varies at most
   1.10 times its red, or Skeledirge's party icon, whose orange varies in green
   as much as a fire's gradient (1.70 to 2.20 times red) but keeps its blue
   nearly flat (stddev 9.4 to 13.4, where the gradient's is 18.2 or more). *)
type texture_limits = {
  solid_stddev_max : float;
  g_over_r_stddev_max : float;
  icon_b_stddev_max : float;
}

let texture =
  {
    solid_stddev_max = 30.;
    g_over_r_stddev_max = 1.4;
    icon_b_stddev_max = 15.5;
  }

let is_card_texture (s : Switch.Solid_color.stats) =
  Switch.Solid_color.sum s.stddev <= texture.solid_stddev_max
  || s.stddev.g <= texture.g_over_r_stddev_max *. s.stddev.r
  || s.stddev.b <= texture.icon_b_stddev_max

let is_pure_yellow m slot =
  match Switch.Solid_color.stats m (row_id slot) with
  | Some (s : Switch.Solid_color.stats) ->
      s.mean.b <= selected_b_max && is_card_texture s
  | None -> false

let read m =
  Option.bind (Battle_slot_menu.read layout m) (fun slot ->
      if is_pure_yellow m slot then Some slot else None)

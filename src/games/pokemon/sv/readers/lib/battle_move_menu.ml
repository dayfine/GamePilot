let layout : Battle_slot_menu.layout =
  {
    id_prefix = "sv.battle_move_menu";
    slot_count = 4;
    box_x = 1760;
    box_w = 80;
    box_h = 20;
    row_top_0 = 620;
    row_pitch = 110;
    navy_stddev_max = 55.;
    min_navy = 1;
    unread_rows_need_steady = false;
    require_slot_0 = true;
    dark_even_rows = true;
  }

let probes ~picture = Battle_slot_menu.probes layout ~picture
let read m = Battle_slot_menu.read layout m

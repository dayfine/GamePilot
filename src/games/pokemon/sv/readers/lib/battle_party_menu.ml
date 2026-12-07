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
let read m = Battle_slot_menu.read layout m

let layout : Battle_slot_menu.layout =
  {
    id_prefix = "sv.battle_menu";
    slot_count = 4;
    box_x = 1760;
    box_w = 100;
    box_h = 30;
    row_top_0 = 719;
    row_pitch = 88;
    navy_stddev_max = 55.;
    min_navy = 2;
    unread_rows_need_steady = true;
    require_slot_0 = false;
    dark_even_rows = true;
  }

let probes ~picture = Battle_slot_menu.probes layout ~picture
let row_id slot = Battle_slot_menu.id_of layout slot
let read m = Battle_slot_menu.read layout m

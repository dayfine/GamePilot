type layout = {
  tab_icon : Switch.Native_box.t;
  slots : int;
  slot_pitch : int;
  icon_x : int;
  icon_y : int;
}

let layout =
  {
    tab_icon = { x = 957; y = 112; w = 12; h = 9 };
    slots = 4;
    slot_pitch = 80;
    icon_x = 210;
    icon_y = 378;
  }

let tab_id = "sv.summary_moves.tab"
let icon_id slot = Printf.sprintf "sv.summary_moves.slot%d" slot
let slots = List.init layout.slots Fun.id

let slot_probes ~picture slot =
  Type_icon.probes ~picture ~id:(icon_id slot) ~x:layout.icon_x
    ~y:(layout.icon_y + (slot * layout.slot_pitch))

let probes ~picture =
  Switch.Box_color.probe ~picture ~id:tab_id layout.tab_icon
  @ List.concat_map (slot_probes ~picture) slots

let slot_icon m slot = Type_icon.read m ~id:(icon_id slot)

let read m =
  match Switch.Box_color.read m tab_id with
  | Some tab when Menu_colors.yellow tab -> Some (List.map (slot_icon m) slots)
  | Some _ | None -> None

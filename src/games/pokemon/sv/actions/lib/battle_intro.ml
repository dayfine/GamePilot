open Sv_readers

let probes ~picture =
  Dialog_box.probes ~picture @ Battle_intro_arrow.probes ~picture

let line m =
  Dialog_box.read m <> Dialog_box.No_dialog || Battle_intro_arrow.shown m

let battle_screen m =
  Option.is_some (Battle_menu.read m)
  || Option.is_some (Battle_move_menu.read m)
  || Option.is_some (Battle_party_menu.read m)

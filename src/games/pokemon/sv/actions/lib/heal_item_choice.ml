module I = Sv_readers.Battle_bag_icons

let preference : Heal_policy.Heal_rule.item_kind -> I.item list = function
  | Hp_restore -> [ Super_potion; Potion ]
  | Poison_cure -> [ Antidote; Full_heal ]

let row_for kind rows =
  List.find_map
    (fun item ->
      List.find_opt (fun (_, held) -> held = item) rows
      |> Option.map (fun (row, _) -> (row, item)))
    (preference kind)

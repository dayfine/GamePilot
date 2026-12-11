let bag_most = 999
let max_repels = 99

let opt ~presence key value doc : Run_options.declared =
  { key; value; presence; doc }

(* The battle medicine's Indigo Plateau Mart lines. *)
let medicine (item, name) =
  opt ~presence:(Default "20") item
    (Int_range (0, bag_most))
    ("how many " ^ name ^ " to buy at Indigo Plateau's Mart (0 to skip)")

let options : Run_options.declared list =
  [
    opt ~presence:(Default "100") "retro-mail"
      (Int_range (0, bag_most))
      "how many Retro Mail to buy at Celadon Dept. Store 4F (0 to skip)";
    opt ~presence:(Default "5") "super-repel"
      (Int_range (0, max_repels))
      "how many Super Repels to buy at Lavender Mart (0 to skip)";
  ]
  @ List.map medicine
      [
        ("full-restore", "Full Restores");
        ("max-potion", "Max Potions");
        ("revive", "Revives");
        ("full-heal", "Full Heals");
      ]

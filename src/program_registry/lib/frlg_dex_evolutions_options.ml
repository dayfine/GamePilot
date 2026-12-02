let max_party_slot = 6
let max_evolutions = 2

let evolve_items =
  [
    "rare-candy";
    "fire-stone";
    "water-stone";
    "thunder-stone";
    "leaf-stone";
    "moon-stone";
    "sun-stone";
  ]

let opt ~presence key value doc : Run_options.declared =
  { key; value; presence; doc }

let options : Run_options.declared list =
  [
    opt ~presence:(Default "1") "slot"
      (Int_range (1, max_party_slot))
      "party slot of the Pokemon to evolve (1-6)";
    opt ~presence:(Default "rare-candy") "item" (One_of evolve_items)
      "rare-candy (feed until evolution) or an evolution stone";
    opt ~presence:(Default "1") "evolutions"
      (Int_range (1, max_evolutions))
      "evolutions to reach when using rare-candy (1 or 2)";
  ]

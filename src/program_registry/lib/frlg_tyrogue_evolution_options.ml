open Descriptor

let opt ?(presence = Run_options.Optional) key value doc : Run_options.declared
    =
  { key; value; presence; doc }

let boxes = Frlg_actions.Pc_box_walk.total_boxes
let positions = Frlg_actions.Pc_box_walk.box_slots
let max_vitamins = Frlg_actions.Equal_stats_vitamins.max_of_one

let options : Run_options.declared list =
  [
    opt ~presence:(Default "box") "from"
      (One_of [ "box"; "party" ])
      "where the spare Tyrogue is: a PC box, or the party already";
    opt "box"
      (Int_range (1, boxes))
      "the spare's PC box, with position; without both, the first Tyrogue \
       outside its living-dex slot";
    opt "position"
      (Int_range (0, positions - 1))
      "the spare's place in its box as a box census counts it: from 0, row by \
       row, six to a row";
    opt ~presence:(Default "10") "protein"
      (Int_range (0, max_vitamins))
      "how many Protein to buy";
    opt ~presence:(Default "10") "iron"
      (Int_range (0, max_vitamins))
      "how many Iron to buy";
  ]

let program make ~fly_slot =
  make ~id:"frlg.tyrogue_evolution" ~name:"Tyrogue Evolution"
    ~category:Dex_collection
    ~description:
      "Makes a spare shiny Tyrogue a Hitmontop with Rare Candies, Protein and \
       Iron."
    ~dir:"dex/tyrogue_evolution" ~backends:[ Mgba; Switch ]
    ?options:(Some (options @ [ fly_slot ]))
    ()

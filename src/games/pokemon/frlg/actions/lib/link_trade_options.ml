let min_slot = 1
let max_slot = 6

let opt ?(presence = Run_options.Optional) key value doc : Run_options.declared
    =
  { key; value; presence; doc }

let decls : Run_options.declared list =
  [
    opt "pairs" Text
      "comma-separated left:right party slot pairs (1-6), e.g. 1:1,2:2";
    opt "slots" Text
      "comma-separated left party slots (1-6) for cyclic touch-trade, e.g. \
       1,2,3,4,5";
    opt ~presence:(Default "1") "receiver_slot"
      (Int_range (min_slot, max_slot))
      "right party slot (1-6) holding the fodder Pokemon in cyclic touch-trade";
    opt ~presence:(Default "false") "touch_trade"
      (One_of [ "true"; "false" ])
      "true: return every traded Pokemon to its owner (round-trip with pairs; \
       with slots, a cycle that close_cycle ends)";
    opt ~presence:(Default "true") "close_cycle"
      (One_of [ "true"; "false" ])
      "with slots: true ends with the first slot's Pokemon back on the left \
       (k+1 trades); false stops after k, the right keeping the last slot's";
    opt ~presence:(Default "true") "allow_evolution"
      (One_of [ "true"; "false" ])
      "true: let trade evolutions finish; false: press B to cancel evolution";
    opt ~presence:(Default "door") "start"
      (One_of [ "door"; "desk" ])
      "door: each console stands outside its town's Center door (town) and \
       walks up to the 2F Direct Corner; desk: each already faces the Direct \
       Corner attendant";
    opt ~presence:(Default "false") "save_at_desk"
      (One_of [ "true"; "false" ])
      "true: save each game once it faces the Direct Corner attendant";
    opt "town" Text
      "per console, with --slot-options SLOT:town=TOWN: the town whose Center \
       door it stands outside (a places-table town, e.g. four_island, \
       cerulean)";
    opt ~presence:(Default "done") "stop_at"
      (One_of [ "desk"; "done" ])
      "desk: end once both consoles face the Direct Corner attendant; done: go \
       on and trade";
  ]

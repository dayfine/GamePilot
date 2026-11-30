let opt key value doc : Run_options.declared =
  { key; value; presence = Optional; doc }

(* A bag stack holds 99; the bag at most 999 of an item. *)
let stack_most = 99
let bag_most = 999

(* The Coin Case holds 9,999 (Frlg_actions.Game_corner.max_coins). *)
let coin_case_most = 9999

let options =
  [
    opt "sell-rare-candy"
      (Int_range (0, stack_most))
      "most Rare Candies 20-sell-rare-candies sells (plan: 47; 0 skips it)";
    opt "keep-rare-candy"
      (Int_range (0, bag_most))
      "Rare Candies 20-sell-rare-candies leaves in the bag (plan: 20)";
    opt "coins"
      (Int_range (1, coin_case_most))
      "coins 21-game-corner-coins fills the Coin Case to (plan: 5600, two \
       Dratini; 2800 for one)";
  ]

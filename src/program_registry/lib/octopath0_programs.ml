open Descriptor

let game =
  {
    game_id = "octopath0";
    game_name = "Octopath Traveler 0";
    delete_save_icons = [];
    switch = None;
  }

let max_rounds = 9999
let max_money = 9_999_999

let money_farm_options : Run_options.declared list =
  [
    {
      key = "rounds";
      value = Int_range (1, max_rounds);
      presence = Default "75";
      doc =
        "The rounds to play: each must take the money and end on the ship, so \
         a round that ends in a reset does not count.";
    };
    {
      key = "money";
      value = Int_range (1, max_money);
      presence = Optional;
      doc = "Stop once this much money has been earned in the run.";
    };
  ]

let money_farm =
  Descriptor.make ~id:"octopath0.money_farm" ~game ~name:"Money Farm"
    ~category:Farming
    ~description:
      "Takes one enemy's money and escapes, again and again, healing on the \
       ship between rounds."
    ~checkpoints:"src/games/octopath0/programs/money_farm/plans"
    ~doc:"docs/guide/octopath0/money_farm.md" ~backends:[ Switch ]
    ~viewport:Native ~rules:Octopath0 ~options:money_farm_options ()

let all = [ money_farm ]

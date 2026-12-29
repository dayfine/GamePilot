open Descriptor

let game =
  {
    game_id = "octopath0";
    game_name = "Octopath Traveler 0";
    delete_save_icons = [];
    switch = None;
  }

let max_battles = 9999
let max_money = 9_999_999

let money_farm_options : Run_options.declared list =
  [
    {
      key = "rounds";
      value = Int_range (1, max_battles);
      presence = Default "50";
      doc = "The most battles to fight before stopping.";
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
      "Fights battles in one spot for money, resting when needed (skeleton: \
       cannot run yet)."
    ~doc:"docs/guide/octopath0/money_farm.md" ~backends:[ Switch ]
    ~viewport:Native ~rules:Octopath0 ~options:money_farm_options ()

let all = [ money_farm ]

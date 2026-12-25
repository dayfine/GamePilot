open Descriptor

let game =
  {
    game_id = "sv";
    game_name = "Pokémon Scarlet and Violet";
    delete_save_icons =
      [
        ("scarlet", "src/games/pokemon/sv/assets/delete-save-icon-scarlet.png");
      ];
    switch = None;
  }

let autostory =
  Descriptor.make ~id:"sv.autostory" ~game ~name:"AutoStory" ~category:Story
    ~description:
      "Plays the Scarlet and Violet story checkpoint by checkpoint on the same \
       save."
    ~doc:"docs/guide/sv/autostory.md"
    ~checkpoints:"src/games/pokemon/sv/programs/autostory/plans"
    ~backends:[ Switch ] ~viewport:Native ~rules:Sv_story
    ~options:
      (Sv_actions.New_game_choices.decls
      @ [ Sv_actions.Game_choice.decl; Sv_actions.Starter_choice.decl ])
    ()

let dex_rewards_options =
  [
    {
      Sv_actions.Game_choice.decl with
      doc =
        "Scarlet or Violet: the game on the console (scarlet when not given)";
    };
    {
      Sv_actions.Party_slot_choice.decl with
      doc = "the party slot the Exp. Candies are used on (1 when not given)";
    };
  ]

let dex_rewards =
  Descriptor.make ~id:"sv.dex_rewards" ~game
    ~name:"Pokédex Rewards and Exp. Candies" ~category:Farming
    ~description:
      "Claims every Pokédex book's rewards, then uses every Exp. Candy on one \
       party member, from the overworld on foot."
    ~doc:"docs/guide/sv/dex_rewards.md"
    ~checkpoints:"src/games/pokemon/sv/programs/dex_rewards/plans"
    ~backends:[ Switch ] ~viewport:Native ~rules:Sv_dex_rewards
    ~options:dex_rewards_options ()

let box_transfer_options =
  [
    {
      Sv_actions.Game_choice.decl with
      doc =
        "Scarlet or Violet: the game on the console, checked on each \
         checkpoint's first attempt (scarlet when not given)";
    };
  ]

let box_transfer =
  Descriptor.make ~id:"sv.box_transfer" ~game ~name:"Box Transfer"
    ~category:Storage
    ~description:
      "Moves the team between the party and the HOME transfer zone (box 31's \
       top row) on the in-game box screen."
    ~doc:"docs/guide/sv/box_transfer.md"
    ~checkpoints:"src/games/pokemon/sv/programs/box_transfer/plans"
    ~backends:[ Switch ] ~viewport:Native ~rules:Sv_story
    ~options:box_transfer_options ()

let tera_multi_farmer =
  Descriptor.make ~id:"sv.tera_multi_farmer" ~game
    ~name:"Tera Raid Multi-Farmer" ~category:Farming
    ~description:
      "Coordinates 2 to 4 consoles to farm a Tera Raid den: the host shares \
       the link code and resets to preserve the den while joiners catch and \
       save."
    ~doc:"docs/guide/sv/tera_multi_farmer.md" ~backends:[ Switch ]
    ~viewport:Native ~rules:Sv_story ~options:Sv_tera_farmer_options.decls
    ~consoles:
      (Multi
         {
           min_consoles = 2;
           max_consoles = 4;
           roles = [ "host"; "joiner_1"; "joiner_2"; "joiner_3" ];
         })
    ()

let all = [ autostory; dex_rewards; box_transfer; tera_multi_farmer ]

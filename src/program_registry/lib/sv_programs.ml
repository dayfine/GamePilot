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
  {
    id = "sv.autostory";
    game;
    name = "AutoStory";
    category = Story;
    description =
      "Plays the Scarlet and Violet story checkpoint by checkpoint on the same \
       save.";
    doc = "docs/guide/sv/autostory.md";
    checkpoints = Some "src/games/pokemon/sv/programs/autostory/plans";
    backends = [ Switch ];
    viewport = Native;
    rules = Sv_story;
    options =
      Sv_actions.New_game_choices.decls
      @ [ Sv_actions.Game_choice.decl; Sv_actions.Starter_choice.decl ];
    console_states = in_game_states;
    consoles = Single;
  }

let dex_rewards =
  {
    id = "sv.dex_rewards";
    game;
    name = "Pokédex Rewards and Exp. Candies";
    category = Farming;
    description =
      "Claims every Pokédex book's rewards, then uses every Exp. Candy on one \
       party member, from the overworld on foot.";
    doc = "docs/guide/sv/dex_rewards.md";
    checkpoints = Some "src/games/pokemon/sv/programs/dex_rewards/plans";
    backends = [ Switch ];
    viewport = Native;
    rules = Sv_dex_rewards;
    options =
      [
        {
          Sv_actions.Game_choice.decl with
          doc =
            "Scarlet or Violet: the game on the console (scarlet when not \
             given)";
        };
        {
          Sv_actions.Party_slot_choice.decl with
          doc = "the party slot the Exp. Candies are used on (1 when not given)";
        };
      ];
    console_states = in_game_states;
    consoles = Single;
  }

let box_transfer =
  {
    id = "sv.box_transfer";
    game;
    name = "Box Transfer";
    category = Storage;
    description =
      "Moves the team between the party and the HOME transfer zone (box 31's \
       top row) on the in-game box screen.";
    doc = "docs/guide/sv/box_transfer.md";
    checkpoints = Some "src/games/pokemon/sv/programs/box_transfer/plans";
    backends = [ Switch ];
    viewport = Native;
    rules = Sv_story;
    options =
      [
        {
          Sv_actions.Game_choice.decl with
          doc =
            "Scarlet or Violet: the game on the console, checked on each \
             checkpoint's first attempt (scarlet when not given)";
        };
      ];
    console_states = in_game_states;
    consoles = Single;
  }

let all = [ autostory; dex_rewards; box_transfer ]

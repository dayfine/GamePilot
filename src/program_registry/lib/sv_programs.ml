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
  }

let all = [ autostory ]

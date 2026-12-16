open Descriptor

let game =
  {
    game_id = "swsh";
    game_name = "Pokémon Sword and Shield";
    delete_save_icons =
      [
        ("shield", "src/games/pokemon/swsh/assets/delete-save-icon-shield.png");
      ];
    switch = None;
  }

let autostory =
  {
    id = "swsh.autostory";
    game;
    name = "AutoStory";
    category = Story;
    description =
      "Plays the Sword and Shield story checkpoint by checkpoint to unlock the \
       Crown Tundra DLC.";
    doc = "docs/guide/swsh/autostory.md";
    checkpoints = Some "src/games/pokemon/swsh/programs/autostory/plans";
    backends = [ Switch ];
    viewport = Native;
    rules = Swsh_story;
    options = Swsh_actions.New_game_choices.decls;
    console_states = in_game_states;
    consoles = Single;
  }

let all = [ autostory ]

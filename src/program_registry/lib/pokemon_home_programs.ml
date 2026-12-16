open Descriptor

let game =
  {
    game_id = "pokemon_home";
    game_name = "Pokémon HOME";
    delete_save_icons = [];
    switch = None;
  }

let home_states ~first_checkpoint:_ _ : Console_state.endpoints =
  { starts_on = Any; leaves = Switch_home }

let plza_bank_home =
  {
    id = "pokemon_home.bank-plza";
    game;
    name = "Bank PLZA in HOME";
    category = Storage;
    description =
      "Moves the claimed gifts from the game's box into their Pokémon HOME \
       boxes and saves HOME.";
    doc = "docs/guide/pokemon_home/bank-plza.md";
    checkpoints = Some "src/games/pokemon/plza/programs/bank_home/plans";
    backends = [ Switch ];
    viewport = Native;
    rules = Pokemon_home;
    options = [];
    console_states = home_states;
    consoles = Single;
  }

let sv_game_boxes = 32

let dex_sync_sv_game_decl =
  {
    Sv_actions.Game_choice.decl with
    doc =
      "Scarlet or Violet: which game Pokémon HOME connects to (scarlet when \
       not given).";
  }

let dex_sync_sv_options : Run_options.declared list =
  dex_sync_sv_game_decl
  :: Pokemon_home.Box_sync_options.decls ~game_boxes:sv_game_boxes

let sv_dex_sync =
  {
    id = "pokemon_home.dex-sync-sv";
    game;
    name = "Dex Sync SV in HOME";
    category = Storage;
    description =
      "Moves a range of Pokémon HOME boxes into Scarlet or Violet backwards \
       from Box 32, saves, reopens, and returns them for Pokédex registration; \
       with keep_in_game=true, saves once and leaves them in the game.";
    doc = "docs/guide/pokemon_home/dex-sync-sv.md";
    checkpoints = Some "src/games/pokemon/sv/programs/dex_sync/plans";
    backends = [ Switch ];
    viewport = Native;
    rules = Pokemon_home_dex_sync_sv;
    options = dex_sync_sv_options;
    console_states = home_states;
    consoles = Single;
  }

let home_box_total = 300

let check_sv_team_options : Run_options.declared list =
  [
    dex_sync_sv_game_decl;
    {
      key = "box";
      value = Int_range (1, home_box_total);
      presence = Default "91";
      doc = "The HOME box whose first row holds the team (91 when not given).";
    };
  ]

let sv_team_check =
  {
    id = "pokemon_home.check-sv-team";
    game;
    name = "Check SV Team in HOME";
    category = Storage;
    description =
      "Checks that the first row of a Pokémon HOME box holds the late-game SV \
       team (Skeledirge, Iron Hands, Sylveon, Gholdengo, Azumarill, \
       Annihilape), in any order; nothing is moved.";
    doc = "docs/guide/pokemon_home/check-sv-team.md";
    checkpoints = Some "src/games/pokemon/sv/programs/home_team_check/plans";
    backends = [ Switch ];
    viewport = Native;
    rules = Pokemon_home_team_check_sv;
    options = check_sv_team_options;
    console_states = home_states;
    consoles = Single;
  }

let all = [ plza_bank_home; sv_dex_sync; sv_team_check ]

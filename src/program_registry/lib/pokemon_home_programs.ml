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
       from Box 32, saves, reopens, and returns them for Pokédex registration.";
    doc = "docs/guide/pokemon_home/dex-sync-sv.md";
    checkpoints = Some "src/games/pokemon/sv/programs/dex_sync/plans";
    backends = [ Switch ];
    viewport = Native;
    rules = Pokemon_home_dex_sync_sv;
    options = dex_sync_sv_options;
    console_states = home_states;
  }

let all = [ plza_bank_home; sv_dex_sync ]

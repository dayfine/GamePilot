type backend = Mgba | Switch
type viewport = Nso_gba | Native

type rules =
  | Sv_story
  | Swsh_story
  | Pokemon_grid
  | Plza_story
  | Pokemon_home
  | Pokemon_home_dex_sync_sv
  | Pokemon_home_team_check_sv
  | Sv_dex_rewards
  | Plza_gifts
  | Switch_delete_save
  | Bdsp_underground
  | Bdsp_static_rng
  | Bdsp_battle_catch
  | Bdsp_story
  | Octopath0

type category =
  | Testing
  | Story
  | Glitch_setup
  | Farming
  | Dex_collection
  | Shiny_hunting
  | Gifts
  | Storage
  | System

type switch = {
  title : string;
  home_tile : Switch.Home_screen.tile_color;
  lab_panel : string;
  game_tiles : (string * Switch.Home_screen.tile_color) list;
}

type game = {
  game_id : string;
  game_name : string;
  delete_save_icons : (string * string) list;
  switch : switch option;
}

type console_spec =
  | Single
  | Multi of { min_consoles : int; max_consoles : int; roles : string list }

type t = {
  id : string;
  game : game;
  name : string;
  category : category;
  description : string;
  doc : string;
  checkpoints : string option;
  backends : backend list;
  viewport : viewport;
  rules : rules;
  options : Run_options.declared list;
  console_states :
    first_checkpoint:string option -> Run_options.t -> Console_state.endpoints;
  consoles : console_spec;
}

let in_game_states ~first_checkpoint:_ _ : Console_state.endpoints =
  { starts_on = In_game; leaves = In_game }

let make ~id ~game ~name ~category ~description ~doc ?checkpoints ~backends
    ~viewport ~rules ?(options = []) ?(console_states = in_game_states)
    ?(consoles = Single) () =
  {
    id;
    game;
    name;
    category;
    description;
    doc;
    checkpoints;
    backends;
    viewport;
    rules;
    options;
    console_states;
    consoles;
  }

let category_name = function
  | Testing -> "Testing"
  | Story -> "Story"
  | Glitch_setup -> "Glitch Setup"
  | Farming -> "Farming"
  | Dex_collection -> "Dex Collection"
  | Shiny_hunting -> "Shiny Hunting"
  | Gifts -> "Gifts"
  | Storage -> "Storage"
  | System -> "System"

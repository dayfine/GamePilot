open Descriptor

let game =
  {
    game_id = "switch";
    game_name = "Nintendo Switch";
    delete_save_icons = [];
    switch = None;
  }

let icon_keys games =
  List.concat_map
    (fun (g : Descriptor.game) -> List.map fst g.delete_save_icons)
    games

let game_option games : Run_options.declared =
  {
    key = "game";
    value = One_of (icon_keys games);
    presence = Required;
    doc = "the game whose save data is deleted (by its delete-save icon key)";
  }

let delete_save_states ~first_checkpoint:_ options : Console_state.endpoints =
  let leaves =
    match Run_options.find options "game" with
    | Some g -> Console_state.Switch_home_no_save g
    | None -> Console_state.Switch_home
  in
  { starts_on = Any; leaves }

let delete_save ~games =
  {
    id = "switch.delete-save";
    game;
    name = "Delete Save Data";
    category = System;
    description =
      "Deletes one game's save data from System Settings and returns to HOME.";
    doc = "docs/guide/switch/delete-save.md";
    checkpoints = Some "src/games/switch/programs/delete_save/plans";
    backends = [ Switch ];
    viewport = Native;
    rules = Switch_delete_save;
    options = [ game_option games ];
    console_states = delete_save_states;
    consoles = Single;
  }

let all ~games = [ delete_save ~games ]

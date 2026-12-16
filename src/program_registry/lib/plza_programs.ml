open Descriptor

(* plza's icon is cut from a capture of that page
   (core/switch/test/images/delete-save/za-page-delete-save-data-for-user.png). *)
let game =
  {
    game_id = "plza";
    game_name = "Pokémon Legends: Z-A";
    delete_save_icons =
      [ ("plza", "src/games/pokemon/plza/assets/delete-save-icon.png") ];
    switch = None;
  }

let autostory_states ~first_checkpoint _ : Console_state.endpoints =
  let from_new_game =
    match first_checkpoint with
    | None -> true
    | Some id -> String.starts_with ~prefix:"00.00" id
  in
  let starts_on =
    if from_new_game then Console_state.Switch_home_no_save "plza"
    else Console_state.In_game
  in
  { starts_on; leaves = In_game }

let autostory =
  {
    id = "plza.autostory";
    game;
    name = "AutoStory";
    category = Story;
    description = "Plays the story from a new game, checkpoint by checkpoint.";
    doc = "docs/guide/plza/autostory.md";
    checkpoints = Some "src/games/pokemon/plza/programs/autostory/plans";
    backends = [ Switch ];
    viewport = Native;
    rules = Plza_story;
    options = Plza_story.New_game_choices.decls @ Plza_story.Starter.decls;
    console_states = autostory_states;
    consoles = Single;
  }

let claim_gifts =
  {
    id = "plza.claim-gifts";
    game;
    name = "Claim Gifts";
    category = Gifts;
    description =
      "Claims the Mystery Gifts of its catalog that have not expired, puts \
       their Pokémon in the Boxes and saves.";
    doc = "docs/guide/plza/claim-gifts.md";
    checkpoints = Some "src/games/pokemon/plza/programs/claim_gifts/plans";
    backends = [ Switch ];
    viewport = Native;
    rules = Plza_gifts;
    options =
      [
        {
          key = "language";
          value = One_of Plza_story.New_game_choices.tags;
          presence = Default "en";
          doc =
            "the game's language, by its language list's tag, in which the \
             Internet gifts' names are found in their list";
        };
      ];
    console_states = in_game_states;
    consoles = Single;
  }

let all = [ autostory; claim_gifts ]

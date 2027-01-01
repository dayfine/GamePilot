(* Options and program descriptor for frlg.autostory. *)

let starter_option : Run_options.declared =
  {
    key = "starter";
    value = Run_options.One_of [ "bulbasaur"; "charmander"; "squirtle" ];
    presence = Run_options.Default "squirtle";
    doc = "starter picked from Oak's table (squirtle is the default)";
  }

let use_mail_glitch_option : Run_options.declared =
  {
    key = "use_mail_glitch";
    value = Run_options.One_of [ "true"; "false" ];
    presence = Run_options.Default "true";
    doc =
      "use Mail Glitch + Lv 100 Lapras carry after Safari Zone (default true; \
       false allowed for squirtle)";
  }

let game_option : Run_options.declared =
  {
    key = Frlg_actions.Census_ledger.game_option;
    value = Run_options.One_of [ "firered"; "leafgreen" ];
    presence = Run_options.Default "firered";
    doc = "the game played: its tile on the Switch HOME and its RNG seed table";
  }

let fossil_option : Run_options.declared =
  {
    key = "fossil";
    value = Run_options.One_of [ "helix"; "dome" ];
    presence = Run_options.Default "helix";
    doc =
      "the Mt. Moon fossil taken in 04.05c: helix (Omanyte) or dome (Kabuto)";
  }

let player_name_option : Run_options.declared =
  {
    key = Frlg_actions.New_game_intro.name_option;
    value = Run_options.Text;
    presence = Run_options.Optional;
    doc =
      "the player's name, typed at the new game's keyboard (up to 7 \
       characters); the game's default without it";
  }

let gender_option : Run_options.declared =
  {
    key = Frlg_actions.New_game_intro.gender_option;
    value = Run_options.One_of [ "boy"; "girl" ];
    presence = Run_options.Default "boy";
    doc =
      "the player character picked in Oak's intro: boy or girl (boy is the \
       default)";
  }

let pre_brock_catches_option : Run_options.declared =
  {
    key = "pre_brock_catches";
    value = Run_options.Int_range (0, 2);
    presence = Run_options.Default "0";
    doc =
      "wild Pokemon to catch in Viridian Forest before Pewter Gym (0 to 2, \
       default 0; buys 4 extra Poke Balls in Viridian Mart when non-zero)";
  }

let sid_finder_option : Run_options.declared =
  {
    key = "sid_finder";
    value = Run_options.One_of [ "true"; "false" ];
    presence = Run_options.Default "false";
    doc =
      "true: 01.02b starts a new game over the first save and the SID Finder \
       times the IDs, keeping the TID and the target's SID for the console. \
       Switch only: mGBA has no console timing to aim with";
  }

let starter_rng_option : Run_options.declared =
  {
    key = "starter_rng";
    value = Run_options.One_of [ "true"; "false" ];
    presence = Run_options.Default "false";
    doc =
      "true: 01.05b takes a shiny starter by Gift RNG on the console's \
       TID/SID. Switch only";
  }

let snorlax_rng_option : Run_options.declared =
  {
    key = "snorlax_rng";
    value = Run_options.One_of [ "true"; "false" ];
    presence = Run_options.Default "false";
    doc =
      "true: 11.01b catches Route 16's Snorlax shiny by Static RNG on the \
       console's TID/SID, with Great Balls 11.01a buys; false: it runs from \
       it. Switch only";
  }

let story_options ~fly_slot =
  [
    starter_option;
    use_mail_glitch_option;
    fly_slot;
    game_option;
    player_name_option;
    gender_option;
    fossil_option;
    pre_brock_catches_option;
    sid_finder_option;
    starter_rng_option;
    snorlax_rng_option;
  ]

let program
    (make :
      id:string ->
      name:string ->
      category:Descriptor.category ->
      description:string ->
      dir:string ->
      backends:Descriptor.backend list ->
      ?options:Run_options.declared list ->
      unit ->
      Descriptor.t) ~fly_slot ~trainer_ids =
  make ~id:"frlg.autostory" ~name:"AutoStory" ~category:Descriptor.Story
    ~description:"Plays the story from a new game to Lavender Town."
    ~dir:"autostory"
    ~backends:[ Descriptor.Mgba; Descriptor.Switch ]
    ~options:
      (story_options ~fly_slot @ Frlg_actions.Sid_finder.declared
      @ (Frlg_actions.Calibration_candies.declared :: trainer_ids))
    ()

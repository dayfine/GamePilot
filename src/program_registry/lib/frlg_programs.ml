open Descriptor

(* FireRed's tile on HOME: its orange background and Charizard, 0.41 of the
   art; other games' tiles 0.05 at most. RGB, each bound 0 to 255. *)
let fire_red_tile : Switch.Home_screen.tile_color =
  let red_from = 200 and green_from = 40 in
  let full = 255 and green_to = 170 and blue_to = 100 in
  { min = (red_from, green_from, 0); max = (full, green_to, blue_to) }

(* LeafGreen's tile: its green background and Venusaur, 0.26 of the art with
   the "playing" badge over it and 0.32 without (the reader wants 0.2);
   FireRed's, Scarlet's and Violet's 0.05 at most. *)
let leaf_green_tile : Switch.Home_screen.tile_color =
  let red_from = 60 and green_from = 170 in
  let red_to = 230 and full = 255 and blue_to = 130 in
  { min = (red_from, green_from, 0); max = (red_to, full, blue_to) }

(* Each icon is 82x82 frame pixels of the 90 px icon at (90, 30) on its
   "Delete Save Data for <user>" page, 4 px in. No FireRed page was captured:
   firered's is the game list's 135 px icon (game-list-za-first.png, at (157,
   397)) scaled to 90 px (Lanczos), then cut the same way; Z-A's made so
   scores 0.0054 on its page against the reader's 0.02. *)
let game =
  {
    game_id = "frlg";
    game_name = "Pokémon FireRed/LeafGreen";
    delete_save_icons =
      [
        ("firered", "src/games/pokemon/frlg/assets/delete-save-icon-firered.png");
      ];
    switch =
      Some
        {
          title = "FireRed";
          home_tile = fire_red_tile;
          lab_panel = "PokemonFRLG:AutoStory";
          game_tiles = [ ("leafgreen", leaf_green_tile) ];
        };
  }

(* [dir] is the program's folder under programs/, its group first; its guide
   page is named by its id alone. *)
let program ~id ~name ~category ~description ~dir ~backends ?(options = []) () =
  Descriptor.make ~id ~game ~name ~category ~description
    ~doc:("docs/guide/" ^ String.map (function '.' -> '/' | c -> c) id ^ ".md")
    ~checkpoints:("src/games/pokemon/frlg/programs/" ^ dir ^ "/plans")
    ~backends ~viewport:Nso_gba ~rules:Pokemon_grid ~options ()

let opt ?(presence = Run_options.Optional) key value doc : Run_options.declared
    =
  { key; value; presence; doc }

(* The slot (of six) whose member flies, for the programs whose plans fly
   (Frlg_actions.Fly_args): a per-run choice, not kept in the repo. *)
let fly_slot_option =
  opt "fly_slot"
    (Int_range (1, 6))
    "party slot (from 1) of the member that flies; without it the first member \
     whose moves include FLY flies; each Fly checks its menu lists FLY"

let sweeper_option =
  opt ~presence:(Default "blastoise") "sweeper" Text
    "party member that leads and sweeps battles (species slug)"

let sevii_story =
  program ~id:"frlg.sevii_story" ~name:"Sevii Story" ~category:Story
    ~description:"Plays the Sevii Islands story after the Cinnabar Gym."
    ~dir:"autostory/sevii_story" ~backends:[ Mgba; Switch ]
    ~options:
      [ Frlg_autostory_options.game_option; sweeper_option; fly_slot_option ]
    ()

let catch_balls = [ "poke-ball"; "great-ball"; "ultra-ball"; "luxury-ball" ]

let mail_glitch_options : Run_options.declared list =
  [
    Frlg_autostory_options.game_option;
    sweeper_option;
    opt "ball" (One_of catch_balls)
      "the ball 02's Spearow catch needs in the bag (overrides the plan's \
       poke-ball)";
    {
      key = "depleted-move";
      value = Text;
      presence = Default "blizzard";
      doc =
        "sweeper move whose PP is drained on Route 8 so the Leppa Berry fires";
    };
    {
      key = "route";
      value = One_of [ "pre_e4" ];
      presence = Optional;
      doc =
        "plan route manifest under plans/routes/ (omit for the post-E4 Victory \
         Road route)";
    };
    fly_slot_option;
  ]

let mail_glitch =
  program ~id:"frlg.mail_glitch" ~name:"Mail Glitch" ~category:Glitch_setup
    ~description:
      "Turns on the Mail Glitch against Lea & Jed on Route 16 and copies one \
       item with it."
    ~dir:"glitch/mail_glitch" ~backends:[ Mgba; Switch ]
    ~options:mail_glitch_options ()

(* For a program whose plans are the same in both games: the game picks only its
   tile. *)
let tile_game_option : Run_options.declared =
  {
    Frlg_autostory_options.game_option with
    doc = "the game played: its tile on the Switch HOME";
  }

let ace_setup =
  program ~id:"frlg.ace_setup" ~name:"ACE Setup" ~category:Glitch_setup
    ~description:
      "Sets up arbitrary code execution: the ? Mail puts species 0x0351 in Box \
       3 slot 1."
    ~dir:"glitch/ace/setup" ~backends:[ Mgba; Switch ]
    ~options:[ tile_game_option; fly_slot_option ]
    ()

(* The most of one item the bag holds. *)
let bag_most = 999

let ace_options : Run_options.declared list =
  [
    tile_game_option;
    {
      key = "item";
      value =
        One_of
          [
            "master-ball";
            "luxury-ball";
            "rare-candy";
            "metal-coat";
            "kings-rock";
            "sun-stone";
            "moon-stone";
          ];
      presence = Required;
      doc = "the item the code makes, 999 of it in the PC's item storage";
    };
    {
      key = "withdraw";
      value = Int_range (1, bag_most);
      presence = Required;
      doc = "how many of them go from the PC to the bag";
    };
  ]

let ace =
  program ~id:"frlg.ace" ~name:"ACE" ~category:Glitch_setup
    ~description:
      "Runs code typed as PC box names through species 0x0351: 999 of an item \
       in the PC, some of them to the bag."
    ~dir:"glitch/ace/run" ~backends:[ Mgba; Switch ] ~options:ace_options ()

let supplies_options = Frlg_supplies_options.options @ [ fly_slot_option ]

let supplies =
  program ~id:"frlg.supplies" ~name:"Supplies" ~category:Farming
    ~description:
      "Stocks what other programs use up: Retro Mail and Super Repels, and \
       battle medicine for legendary catches."
    ~dir:"supplies" ~backends:[ Mgba; Switch ] ~options:supplies_options ()

let max_candies = 99

let team_training_options : Run_options.declared list =
  [
    opt ~presence:(Default "98") "candies"
      (Int_range (1, max_candies))
      "how many Rare Candies to duplicate into the bag";
    fly_slot_option;
  ]

let team_training =
  program ~id:"frlg.team_training" ~name:"Team Training" ~category:Farming
    ~description:"Copies Rare Candies with the Mail Glitch to level the team."
    ~dir:"team_training" ~backends:[ Mgba; Switch ]
    ~options:team_training_options ()

let catcher_prep =
  program ~id:"frlg.catcher_prep" ~name:"Catcher Prep" ~category:Farming
    ~description:
      "Catches Paras and levels it into a Spore Parasect for wild hunts."
    ~dir:"dex/catcher_prep" ~backends:[ Mgba; Switch ]
    ~options:[ fly_slot_option ] ()

let dex_evolutions =
  program ~id:"frlg.dex_evolutions" ~name:"Dex Evolutions"
    ~category:Dex_collection
    ~description:
      "Evolves a party Pokemon with Rare Candies or an evolution stone."
    ~dir:"dex/evolutions" ~backends:[ Mgba; Switch ]
    ~options:Frlg_dex_evolutions_options.options ()

module W = Frlg_actions.Wild_rng_plan

let trainer_id_options : Run_options.declared list =
  [
    opt "tid"
      (Int_range (0, W.max_id))
      "your trainer ID (overrides GAMEPILOT_FRLG_TID and trainer_ids.json)";
    opt "sid"
      (Int_range (0, W.max_id))
      "your secret ID (overrides GAMEPILOT_FRLG_SID and trainer_ids.json)";
  ]

let attempts_option kind =
  opt "attempts"
    (Int_range (1, W.max_attempts))
    (Printf.sprintf
       "max RNG reset attempts per checkpoint (default: the plan's, or %d)"
       (Frlg_actions.Hunt_defaults.of_kind kind).tries)

(* The fork's FRLG AutoStory (its StoryData plans). *)
let autostory =
  Frlg_autostory_options.program program ~fly_slot:fly_slot_option
    ~trainer_ids:trainer_id_options

let ball_option balls =
  opt "ball" (One_of balls)
    "the ball to throw (overrides each catch plan's default)"

let most_balls_option =
  opt "balls"
    (Int_range (1, bag_most))
    "max balls to throw per catch attempt (overrides plan default)"

let battler_option =
  opt "battler" Text
    "party member (species slug) that fights trainer battles on walks, \
     switched in on each battle's first turn so the lead stays in front for \
     wild catches; withdraw_battler withdraws it (default: the lead fights)"

let dex_collection_options : Run_options.declared list =
  [
    sweeper_option;
    opt ~presence:(Default "true") "shiny"
      (One_of [ "true"; "false" ])
      "true: timed RNG shiny catch or claim (default); false: regular \
       encounter and catch or direct gift claim, skipping RNG resets and shiny \
       checks";
    ball_option catch_balls;
    most_balls_option;
    opt "catch_mode"
      (One_of [ "throw_only"; "phase1"; "phase2"; "spore_ball" ])
      "wild catch strategy (overrides each plan's catch_mode)";
    opt "cal_ball_row"
      (Int_range (0, Frlg_actions.Capture_plan.max_cal_ball_row))
      "0-based Poké Balls pocket row for non-shiny calibration catches \
       (default: the plan's ball; e.g. 1 for Master Ball)";
    attempts_option Grass_or_surf;
    opt ~presence:(Default "everything") "target"
      (One_of
         [
           "everything";
           "missing-on-dex";
           "version-exclusive";
           "version-exclusive-uncaught";
           "specific-list";
         ])
      "which species to catch (everything, missing-on-dex: those short in the \
       box census; version-exclusive: lines only the save's game has)";
    opt "species" Text
      "comma-separated species slugs for target=specific-list (e.g. \
       ekans,voltorb)";
    opt "sell-rare-candy"
      (Int_range (0, max_candies))
      "most Rare Candies 20-sell-rare-candies sells (plan: 47; 0 skips it)";
    opt "keep-rare-candy"
      (Int_range (0, bag_most))
      "Rare Candies 20-sell-rare-candies leaves in the bag (plan: 20)";
  ]
  @ Frlg_actions.
      [
        Game_corner.coins_declared;
        Census_ledger.census_declared;
        Census_ledger.game_declared;
        Evolve_catch.declared;
        Evolve_catch.stage_declared;
        Calibration_candies.declared;
      ]
  @ trainer_id_options
  @ [ fly_slot_option; battler_option ]

let dex_collection =
  program ~id:"frlg.dex_collection" ~name:"Dex Collection"
    ~category:Dex_collection
    ~description:
      "Catches Pokemon the Pokedex lacks, toward the National Pokedex."
    ~dir:"dex/collection" ~backends:[ Mgba; Switch ]
    ~options:(dex_collection_options @ [ Frlg_actions.Unown_hunt.declared ])
    ()

(* The legendary and event-island chains, moved out of dex_collection's catch
   list (docs/design/frlg/FRLG-Dex-Plans-Audit.md): the same catch options,
   as their catch plans are dex_collection's. *)
let legendaries =
  program ~id:"frlg.legendaries" ~name:"Legendaries" ~category:Dex_collection
    ~description:
      "Walks to each legendary (Articuno, Moltres, Mewtwo, Ho-Oh, Lugia, \
       Deoxys) and catches it shiny."
    ~dir:"dex/legendaries" ~backends:[ Mgba; Switch ]
    ~options:dex_collection_options ()

(* The quick way to 60 species: plain catches of the lowest stages, one
   location at a time, then their evolutions. *)
let national_dex =
  program ~id:"frlg.national_dex" ~name:"National Dex" ~category:Dex_collection
    ~description:
      "Catches new species one location at a time, then evolves them, saving \
       after each, toward the 60 that unlock the National Dex."
    ~dir:"dex/national_dex" ~backends:[ Mgba; Switch ]
    ~options:
      [
        {
          Frlg_autostory_options.game_option with
          doc =
            "the game played: its tile on the Switch HOME, and which version's \
             species are caught and evolved";
        };
        ball_option (catch_balls @ [ "master-ball" ]);
        most_balls_option;
        fly_slot_option;
        battler_option;
      ]
    ()

let wild_rng =
  program ~id:"frlg.wild_rng" ~name:"Wild RNG" ~category:Shiny_hunting
    ~description:
      "Catches a chosen shiny wild Pokemon by timing the game's random numbers."
    ~dir:"rng/wild" ~backends:[ Mgba ]
    ~options:
      (attempts_option Grass_or_surf
       :: Frlg_actions.Calibration_candies.declared :: trainer_id_options
      @ [ fly_slot_option ])
    ()

let static_rng =
  program ~id:"frlg.static_rng" ~name:"Static RNG" ~category:Shiny_hunting
    ~description:
      "Catches a shiny static Pokemon by timing the game's random numbers."
    ~dir:"rng/static" ~backends:[ Mgba; Switch ]
    ~options:
      ([
         Frlg_actions.Static_targets.target_declared;
         opt ~presence:(Default "luxury-ball") "ball" (One_of catch_balls)
           "the ball to throw when catching the shiny static encounter";
         opt ~presence:(Default "99") "balls"
           (Int_range (1, bag_most))
           "max balls to throw per catch attempt";
         attempts_option Static;
         Frlg_actions.Calibration_candies.declared;
       ]
      @ trainer_id_options)
    ()

let gift_rng =
  program ~id:"frlg.gift_rng" ~name:"Gift RNG" ~category:Shiny_hunting
    ~description:
      "Claims a shiny gift Pokemon by timing the game's random numbers."
    ~dir:"rng/gift" ~backends:[ Mgba; Switch ]
    ~options:
      (Frlg_autostory_options.game_option
       :: Frlg_actions.Gift_targets.target_declared :: attempts_option Gift
       :: Frlg_actions.Calibration_candies.declared :: trainer_id_options
      @ [ fly_slot_option ])
    ()

(* The fork's SidHelper: Switch only, as its timing is the Switch's frame. *)
let sid_finder =
  program ~id:"frlg.sid_finder" ~name:"SID Finder" ~category:Shiny_hunting
    ~description:
      "Starts a new game at a chosen RNG advance and lists the secret IDs it \
       may have drawn."
    ~dir:"rng/sid_finder" ~backends:[ Switch ]
    ~options:Frlg_actions.Sid_finder.declared ()

let all =
  [
    autostory;
    sevii_story;
    mail_glitch;
    ace_setup;
    ace;
    supplies;
    team_training;
    catcher_prep;
    dex_collection;
    legendaries;
    national_dex;
    dex_evolutions;
    Frlg_tyrogue_evolution_options.program program ~fly_slot:fly_slot_option;
    Frlg_link_trade_options.program ~game;
    Frlg_living_dex_options.program program;
    Frlg_living_dex_tour_options.program program;
    Frlg_release_box_options.program program;
    wild_rng;
    static_rng;
  ]
  @ Frlg_roaming_rng_options.programs program ~fly_slot:fly_slot_option
      ~attempts:(attempts_option Roaming) ~trainer_ids:trainer_id_options
  @ [
      gift_rng;
      sid_finder;
      Frlg_egg_rng_options.program program ~fly_slot:fly_slot_option
        ~trainer_ids:trainer_id_options;
    ]

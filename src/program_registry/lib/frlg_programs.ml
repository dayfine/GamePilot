open Descriptor
module A = Frlg_actions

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

let frlg ?(backends = [ Mgba; Switch ]) category id name dir options description
    =
  program ~id:("frlg." ^ id) ~name ~category ~description ~dir ~backends
    ~options ()

let opt ?(presence = Run_options.Optional) key value doc : Run_options.declared
    =
  { key; value; presence; doc }

let int_opt ?presence ?(lo = 1) key hi doc =
  opt ?presence key (Int_range (lo, hi)) doc

let choice_opt ?presence key values doc = opt ?presence key (One_of values) doc

(* The most of one item the bag holds. *)
let bag_most = 999
let max_candies = 99
let catch_balls = [ "poke-ball"; "great-ball"; "ultra-ball"; "luxury-ball" ]
let game_option = Frlg_autostory_options.game_option
let game_option_doc doc = { game_option with doc }

(* The slot (of six) whose member flies, for the programs whose plans fly
   (Frlg_actions.Fly_args): a per-run choice, not kept in the repo. *)
let fly_slot_option =
  int_opt "fly_slot" 6
    "party slot (from 1) of the member that flies; without it the first member \
     whose moves include FLY flies; each Fly checks its menu lists FLY"

let sweeper_option =
  opt ~presence:(Default "blastoise") "sweeper" Text
    "party member that leads and sweeps battles (species slug)"

(* The ACE programs hunt nothing, so the game picks only its tile. *)
let ace_game_option =
  game_option_doc "the game played: its tile on the Switch HOME"

let trainer_id_options =
  let max_id = A.Wild_rng_plan.max_id in
  [
    int_opt ~lo:0 "tid" max_id
      "your trainer ID (overrides GAMEPILOT_FRLG_TID and trainer_ids.json)";
    int_opt ~lo:0 "sid" max_id
      "your secret ID (overrides GAMEPILOT_FRLG_SID and trainer_ids.json)";
  ]

let attempts_option kind =
  int_opt "attempts" A.Wild_rng_plan.max_attempts
    (Printf.sprintf
       "max RNG reset attempts per checkpoint (default: the plan's, or %d)"
       (A.Hunt_defaults.of_kind kind).tries)

let rng_options ?(fly = true) kind extra =
  extra
  @ attempts_option kind :: A.Calibration_candies.declared :: trainer_id_options
  @ if fly then [ fly_slot_option ] else []

let ball_option balls =
  choice_opt "ball" balls
    "the ball to throw (overrides each catch plan's default)"

let most_balls_option =
  int_opt "balls" bag_most
    "max balls to throw per catch attempt (overrides plan default)"

let battler_option =
  opt "battler" Text
    "party member (species slug) that fights trainer battles on walks, \
     switched in on each battle's first turn so the lead stays in front for \
     wild catches; withdraw_battler withdraws it (default: the lead fights)"

let mail_glitch_options =
  [
    game_option;
    sweeper_option;
    choice_opt "ball" catch_balls
      "the ball 02's Spearow catch needs in the bag (overrides the plan's \
       poke-ball)";
    opt ~presence:(Default "blizzard") "depleted-move" Text
      "sweeper move whose PP is drained on Route 8 so the Leppa Berry fires";
    choice_opt "route" [ "pre_e4" ]
      "plan route manifest under plans/routes/ (omit for the post-E4 Victory \
       Road route)";
    fly_slot_option;
  ]

let ace_options =
  [
    ace_game_option;
    choice_opt ~presence:Required "item"
      [
        "master-ball";
        "luxury-ball";
        "rare-candy";
        "metal-coat";
        "kings-rock";
        "sun-stone";
        "moon-stone";
      ]
      "the item the code makes, 999 of it in the PC's item storage";
    int_opt ~presence:Required "withdraw" bag_most
      "how many of them go from the PC to the bag";
  ]

let dex_collection_options =
  [
    sweeper_option;
    choice_opt ~presence:(Default "true") "shiny" [ "true"; "false" ]
      "true: timed RNG shiny catch or claim (default); false: regular \
       encounter and catch or direct gift claim, skipping RNG resets and shiny \
       checks";
    ball_option catch_balls;
    most_balls_option;
    choice_opt "catch_mode"
      [ "throw_only"; "phase1"; "phase2"; "spore_ball" ]
      "wild catch strategy (overrides each plan's catch_mode)";
    int_opt ~lo:0 "cal_ball_row" A.Capture_plan.max_cal_ball_row
      "0-based Poké Balls pocket row for non-shiny calibration catches \
       (default: the plan's ball; e.g. 1 for Master Ball)";
    attempts_option Grass_or_surf;
    choice_opt ~presence:(Default "everything") "target"
      [
        "everything";
        "missing-on-dex";
        "version-exclusive";
        "version-exclusive-uncaught";
        "specific-list";
      ]
      "which species to catch (everything, missing-on-dex: those short in the \
       box census; version-exclusive: lines only the save's game has)";
    opt "species" Text
      "comma-separated species slugs for target=specific-list (e.g. \
       ekans,voltorb)";
    int_opt ~lo:0 "sell-rare-candy" max_candies
      "most Rare Candies 20-sell-rare-candies sells (plan: 47; 0 skips it)";
    int_opt ~lo:0 "keep-rare-candy" bag_most
      "Rare Candies 20-sell-rare-candies leaves in the bag (plan: 20)";
    A.Game_corner.coins_declared;
    A.Census_ledger.census_declared;
    A.Census_ledger.game_declared;
    A.Evolve_catch.declared;
    A.Evolve_catch.stage_declared;
    A.Calibration_candies.declared;
  ]
  @ trainer_id_options
  @ [ fly_slot_option; battler_option ]

let national_dex_options =
  [
    game_option_doc
      "the game played: its tile on the Switch HOME, and which version's \
       species are caught and evolved";
    ball_option (catch_balls @ [ "master-ball" ]);
    most_balls_option;
    fly_slot_option;
    battler_option;
  ]

let static_rng_options =
  rng_options ~fly:false Static
    [
      A.Static_targets.target_declared;
      choice_opt ~presence:(Default "luxury-ball") "ball" catch_balls
        "the ball to throw when catching the shiny static encounter";
      int_opt ~presence:(Default "99") "balls" bag_most
        "max balls to throw per catch attempt";
    ]

let all =
  [
    (* The fork's FRLG AutoStory (its StoryData plans). *)
    Frlg_autostory_options.program program ~fly_slot:fly_slot_option
      ~trainer_ids:trainer_id_options;
    frlg Story "sevii_story" "Sevii Story" "autostory/sevii_story"
      [ game_option; sweeper_option; fly_slot_option ]
      "Plays the Sevii Islands story after the Cinnabar Gym.";
    frlg Glitch_setup "mail_glitch" "Mail Glitch" "glitch/mail_glitch"
      mail_glitch_options
      "Turns on the Mail Glitch against Lea & Jed on Route 16 and copies one \
       item with it.";
    frlg Glitch_setup "ace_setup" "ACE Setup" "glitch/ace/setup"
      [ ace_game_option; fly_slot_option ]
      "Sets up arbitrary code execution: the ? Mail puts species 0x0351 in Box \
       3 slot 1.";
    frlg Glitch_setup "ace" "ACE" "glitch/ace/run" ace_options
      "Runs code typed as PC box names through species 0x0351: 999 of an item \
       in the PC, some of them to the bag.";
    frlg Farming "supplies" "Supplies" "supplies"
      (Frlg_supplies_options.options @ [ fly_slot_option ])
      "Stocks what other programs use up: Retro Mail and Super Repels, and \
       battle medicine for legendary catches.";
    frlg Farming "team_training" "Team Training" "team_training"
      [
        int_opt ~presence:(Default "98") "candies" max_candies
          "how many Rare Candies to duplicate into the bag";
        fly_slot_option;
      ]
      "Copies Rare Candies with the Mail Glitch to level the team.";
    frlg Farming "catcher_prep" "Catcher Prep" "dex/catcher_prep"
      [ fly_slot_option ]
      "Catches Paras and levels it into a Spore Parasect for wild hunts.";
    frlg Dex_collection "dex_collection" "Dex Collection" "dex/collection"
      (dex_collection_options @ [ A.Unown_hunt.declared ])
      "Catches Pokemon the Pokedex lacks, toward the National Pokedex.";
    (* The legendary and event-island chains, moved out of dex_collection's
       catch list (docs/design/frlg/FRLG-Dex-Plans-Audit.md): the same catch
       options, as their catch plans are dex_collection's. *)
    frlg Dex_collection "legendaries" "Legendaries" "dex/legendaries"
      dex_collection_options
      "Walks to each legendary (Zapdos, Articuno, Moltres, Mewtwo, Ho-Oh, \
       Lugia, Deoxys) and catches it shiny.";
    (* The quick way to 60 species: plain catches of the lowest stages, one
       location at a time, then their evolutions. *)
    frlg Dex_collection "national_dex" "National Dex" "dex/national_dex"
      national_dex_options
      "Catches new species one location at a time, then evolves them, saving \
       after each, toward the 60 that unlock the National Dex.";
    frlg Dex_collection "dex_evolutions" "Dex Evolutions" "dex/evolutions"
      Frlg_dex_evolutions_options.options
      "Evolves a party Pokemon with Rare Candies or an evolution stone.";
    Frlg_tyrogue_evolution_options.program program ~fly_slot:fly_slot_option;
    Frlg_link_trade_options.program ~game;
    Frlg_living_dex_options.program program;
    Frlg_living_dex_tour_options.program program;
    Frlg_release_box_options.program program;
    frlg ~backends:[ Mgba ] Shiny_hunting "wild_rng" "Wild RNG" "rng/wild"
      (rng_options Grass_or_surf [])
      "Catches a chosen shiny wild Pokemon by timing the game's random numbers.";
    frlg Shiny_hunting "static_rng" "Static RNG" "rng/static" static_rng_options
      "Catches a shiny static Pokemon by timing the game's random numbers.";
  ]
  @ Frlg_roaming_rng_options.programs program ~fly_slot:fly_slot_option
      ~attempts:(attempts_option Roaming) ~trainer_ids:trainer_id_options
  @ [
      frlg Shiny_hunting "gift_rng" "Gift RNG" "rng/gift"
        (rng_options Gift [ game_option; A.Gift_targets.target_declared ])
        "Claims a shiny gift Pokemon by timing the game's random numbers.";
      (* The fork's SidHelper: Switch only, as its timing is the Switch's
         frame. *)
      frlg ~backends:[ Switch ] Shiny_hunting "sid_finder" "SID Finder"
        "rng/sid_finder" A.Sid_finder.declared
        "Starts a new game at a chosen RNG advance and lists the secret IDs it \
         may have drawn.";
      Frlg_egg_rng_options.program program ~fly_slot:fly_slot_option
        ~trainer_ids:trainer_id_options;
    ]

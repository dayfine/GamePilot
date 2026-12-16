open Descriptor

let game =
  {
    game_id = "bdsp";
    game_name = "Pokémon Brilliant Diamond / Shining Pearl";
    delete_save_icons = [];
    switch = None;
  }

let max_underground_cycles = 999
let max_underground_slates = 99

let mode_values =
  [
    "farm";
    "check-bag";
    "check-map";
    "step-refresh";
    "step-read-map";
    "step-route-one";
    "step-dig-one";
  ]

let mode_option : Run_options.declared =
  {
    key = "mode";
    value = Run_options.One_of mode_values;
    presence = Run_options.Default "farm";
    doc =
      "farm: full Grand Underground shard loop; check-bag: inspect Treasures \
       pocket; check-map: capture full-sized map (Y -> A); step-refresh / \
       step-read-map / step-route-one / step-dig-one: isolated single-step \
       verification modes.";
  }

let door_option : Run_options.declared =
  {
    key = "door";
    value = Run_options.One_of [ "south"; "north" ];
    presence = Run_options.Default "south";
    doc = "Starting Hideaway doorway for step-route-one (south or north).";
  }

let cycles_option : Run_options.declared =
  {
    key = "cycles";
    value = Run_options.Int_range (1, max_underground_cycles);
    presence = Run_options.Default "15";
    doc = "Number of Hideaway doorway-refresh cycles to run in farm mode.";
  }

let slates_option : Run_options.declared =
  {
    key = "slates";
    value = Run_options.Int_range (1, max_underground_slates);
    presence = Run_options.Default "14";
    doc =
      "Ramanas Park slate budget (1 Shard L or 3 Shard S per slate); stops \
       once reached.";
  }

let underground_options =
  [ mode_option; door_option; cycles_option; slates_option ]

let underground =
  {
    id = "bdsp.underground";
    game;
    name = "Grand Underground";
    category = Farming;
    description =
      "Farms Mysterious Shards and treasures in the Grand Underground.";
    doc = "docs/guide/bdsp/underground.md";
    checkpoints = Some "src/games/pokemon/bdsp/programs/underground/plans";
    backends = [ Switch ];
    viewport = Native;
    rules = Bdsp_underground;
    options = underground_options;
    console_states = in_game_states;
    consoles = Single;
  }

let battle_catch =
  {
    id = "bdsp.battle_catch";
    game;
    name = "Battle Catch";
    category = Shiny_hunting;
    description =
      "Catches an active BDSP wild encounter using Sleep or Paralysis, \
       optional tank heavy-chipping to 20–30%, False Swipe to 1 HP, and Poké \
       Balls.";
    doc = "docs/guide/bdsp/battle_catch.md";
    checkpoints = Some "src/games/pokemon/bdsp/programs/battle_catch/plans";
    backends = [ Switch ];
    viewport = Native;
    rules = Bdsp_battle_catch;
    options = Bdsp_battle_catch_options.all;
    console_states = in_game_states;
    consoles = Single;
  }

let static_delay_limit_ms = 5000
let static_max_attempts = 999
let static_min_timeout_s = 60
let static_max_timeout_s = 3600

let static_target_values =
  List.map
    (fun (t : Bdsp_rng.Static_targets.t) -> t.id)
    Bdsp_rng.Static_targets.all

let static_advance_offset_limit = 20
let static_min_max_advance = 500
let static_max_max_advance = 3500

let static_rng_options : Run_options.declared list =
  [
    {
      key = "target";
      value = Run_options.One_of static_target_values;
      presence = Run_options.Default "kyogre";
      doc = "Static legendary target species slug from Static_targets.all.";
    };
    {
      key = "shiny";
      value =
        Run_options.One_of [ "any"; "star"; "square"; "include_non_shiny" ];
      presence = Run_options.Default "any";
      doc =
        "Required shiny class: any, star, square, or include_non_shiny (accept \
         non-shiny for calibration).";
    };
    {
      key = "delay_ms";
      value =
        Run_options.Int_range (-static_delay_limit_ms, static_delay_limit_ms);
      presence = Run_options.Default "200";
      doc =
        "Calibration offset in ms added to the timed encounter confirm press. \
         It does not move a trigger_model=continuous confirm; a positive value \
         only opens the cry dialog that much earlier.";
    };
    {
      key = "advance_offset";
      value =
        Run_options.Int_range
          (-static_advance_offset_limit, static_advance_offset_limit);
      presence = Run_options.Default "0";
      doc =
        "Signed adjustment to the modeled advances after confirm, from a \
         calibration catch. Added under either trigger_model; the continuous \
         delays are fitted with 0, so a reset-calibrated offset does not carry \
         over.";
    };
    {
      key = "trigger_model";
      value = Run_options.One_of [ "reset"; "continuous" ];
      presence = Run_options.Default "reset";
      doc =
        "Timeline the final confirm is counted on: reset (restarted at the cry \
         dialog) or continuous (the chamber timeline kept running from the 1PK \
         anchor).";
    };
    {
      key = "max_attempts";
      value = Run_options.Int_range (1, static_max_attempts);
      presence = Run_options.Default "20";
      doc = "Maximum soft-reset attempts before stopping.";
    };
    {
      key = "seed_timeout_s";
      value = Run_options.Int_range (static_min_timeout_s, static_max_timeout_s);
      presence = Run_options.Default "600";
      doc =
        "Maximum seconds to wait for 0PK pedestal seed recovery per attempt.";
    };
    {
      key = "max_advance";
      value =
        Run_options.Int_range (static_min_max_advance, static_max_max_advance);
      presence = Run_options.Default "2500";
      doc =
        "Latest advance a target may lie at. A seed with no matching shiny by \
         then is rejected before the slate and soft-reset, and the in-chamber \
         search (also after the final re-anchor) never plans past it.";
    };
    {
      key = "start";
      value = Run_options.One_of [ "current"; "reload_save" ];
      presence = Run_options.Default "current";
      doc =
        "Reload the last in-game save before attempt 1, or use the current \
         view.";
    };
  ]

let static_rng =
  {
    id = "bdsp.static_rng";
    game;
    name = "Static Legendary RNG";
    category = Shiny_hunting;
    description =
      "Hunts shiny static legendaries using 0PK pedestal player-blink seed \
       recovery, in-chamber 1PK re-identification, and timed encounter \
       triggers.";
    doc = "docs/guide/bdsp/static_rng.md";
    checkpoints = Some "src/games/pokemon/bdsp/programs/static_rng/plans";
    backends = [ Switch ];
    viewport = Native;
    rules = Bdsp_static_rng;
    options = static_rng_options;
    console_states = in_game_states;
    consoles = Single;
  }

(* The starter 00.02 picks; the fork's AutoStory offers the three and picks
   Chimchar by default. *)
let starter_option : Run_options.declared =
  {
    key = "starter";
    value = Run_options.One_of [ "turtwig"; "chimchar"; "piplup" ];
    presence = Run_options.Default "chimchar";
    doc = "The starter picked from Rowan's briefcase at Lake Verity.";
  }

(* The fork's BDSP AutoStory (its StoryData plans), from a new game on. *)
let autostory =
  {
    id = "bdsp.autostory";
    game;
    name = "AutoStory";
    category = Story;
    description = "Plays the story from a new game, checkpoint by checkpoint.";
    doc = "docs/guide/bdsp/autostory.md";
    checkpoints = Some "src/games/pokemon/bdsp/programs/autostory/plans";
    backends = [ Switch ];
    viewport = Native;
    rules = Bdsp_story;
    options = [ starter_option ];
    console_states = in_game_states;
    consoles = Single;
  }

let all = [ underground; static_rng; battle_catch; autostory ]

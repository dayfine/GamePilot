type catch_bounds = {
  max_slot : int;
  max_move : int;
  floor_min_pct : int;
  floor_max_pct : int;
  max_balls : int;
  min_turns : int;
  max_turns : int;
  pocket_bound : int;
  max_row : int;
  max_status_tries : int;
  max_count : int;
}

let catch_b =
  {
    max_slot = 6;
    max_move = 4;
    floor_min_pct = 15;
    floor_max_pct = 80;
    max_balls = 99;
    min_turns = 10;
    max_turns = 200;
    pocket_bound = 5;
    max_row = 20;
    max_status_tries = 15;
    max_count = 99;
  }

let int_opt key lo hi default doc : Run_options.declared =
  {
    key;
    value = Run_options.Int_range (lo, hi);
    presence = Run_options.Default default;
    doc;
  }

(* The balls [ball] and [fallback_ball] name. *)
let balls =
  [
    "luxury";
    "ultra";
    "timer";
    "dusk";
    "premier";
    "master";
    "great";
    "poke";
    "quick";
    "dive";
    "nest";
    "net";
  ]

let all : Run_options.declared list =
  [
    {
      key = "target";
      value =
        Run_options.One_of
          [ "groudon"; "kyogre"; "latios"; "latias"; "mewtwo"; "generic" ];
      presence = Run_options.Default "groudon";
      doc = "Target encounter label for logs and policy defaults.";
    };
    {
      key = "ball";
      value = Run_options.One_of balls;
      presence = Run_options.Default "luxury";
      doc =
        "Poké Ball to throw: thrown only once the ball carousel shows it (no \
         icon yet for timer and master, which pause with nothing thrown).";
    };
    int_opt "lead_slot" 1 catch_b.max_slot "1"
      "1-based party slot sent out at battle start.";
    {
      key = "battle_rows";
      value = Run_options.Text;
      presence = Run_options.Optional;
      doc =
        "For a catcher started mid-battle after switches: the party slots the \
         in-battle Pokemon list shows, top to bottom, e.g. 6,1,3,4,5,2 (the \
         first is on the field; overrides lead_slot).";
    };
    {
      key = "fainted_slots";
      value = Run_options.Text;
      presence = Run_options.Optional;
      doc =
        "For a catcher started mid-battle: party slots already fainted, e.g. 2 \
         or 2,5.";
    };
    int_opt "status_slot" 0 catch_b.max_slot "1"
      "1-based party slot of the Sleep or Paralysis move's user (0 disables \
       status).";
    int_opt "status_move" 1 catch_b.max_move "3"
      "1-based move slot of the status move (e.g. Sleep Powder, Stun Spore).";
    int_opt "fallback_status_slot" 0 catch_b.max_slot "0"
      "Optional 1-based party slot of a fallback status move's user, tried \
       once the first status move is given up (0 disables).";
    int_opt "fallback_status_move" 1 catch_b.max_move "3"
      "1-based move slot of the fallback status move.";
    int_opt "status_tries" 1 catch_b.max_status_tries "2"
      "Status turns in a row that may leave the foe without a status before \
       that status move is given up (for the second one, or a pause).";
    int_opt "false_swipe_slot" 0 catch_b.max_slot "1"
      "1-based party slot of False Swipe user (0 disables).";
    int_opt "false_swipe_move" 1 catch_b.max_move "2"
      "1-based move slot of False Swipe.";
    int_opt "setup_slot" 0 catch_b.max_slot "0"
      "Optional 1-based party slot for stat-boosting setup (0 disables).";
    int_opt "setup_move" 1 catch_b.max_move "4"
      "1-based move slot of the setup move (e.g. Swords Dance).";
    int_opt "setup_uses" 1 catch_b.max_slot "2"
      "Number of setup turns to execute once the foe is first statused.";
    int_opt "chipper_slot" 0 catch_b.max_slot "0"
      "Optional 1-based party slot of tank/bruiser heavy-chipper (0 disables).";
    int_opt "chipper_move" 1 catch_b.max_move "1"
      "1-based move slot of the heavy-chipper's safe neutral attack.";
    int_opt "chipper_floor_pct" catch_b.floor_min_pct catch_b.floor_max_pct "30"
      "Stop heavy-chipping once foe HP is at or below this percent.";
    int_opt "wall_slot" 0 catch_b.max_slot "6"
      "Optional 1-based party slot of defensive wall (0 disables).";
    int_opt "wall_heal_move" 0 catch_b.max_move "0"
      "Optional 1-based move slot of wall recovery move (0 uses Bag heal); not \
       used while a Full Restore or Max Potion is left.";
    int_opt "heal_reserve" 0 catch_b.max_slot "2"
      "Once the foe is statused and at its HP target, heal (medicine, the \
       wall's heal move or a switch to the wall) only when this many party \
       Pokemon or fewer can still fight; until then a faint just sends in the \
       next one (0: never heal once balls are due).";
    int_opt "max_balls" 1 catch_b.max_balls "60"
      "Pause after throwing this many balls.";
    int_opt "max_turns" catch_b.min_turns catch_b.max_turns "80"
      "Pause after this many turns to guard against Struggle.";
    int_opt "ball_pocket_steps" (-catch_b.pocket_bound) catch_b.pocket_bound "0"
      "Horizontal pocket steps from initial battle Bag pocket to Poké Balls.";
    int_opt "ball_row" (-catch_b.max_row) catch_b.max_row "-1"
      "First guess of the steps in the X-button Poké Ball carousel to ball, \
       negative Left (-1 = Left once, from the Poké Ball to the last ball); \
       the carousel is then read until it shows ball.";
    {
      key = "fallback_ball";
      value = Run_options.One_of ("none" :: balls);
      presence = Run_options.Default "none";
      doc =
        "Optional higher-rate Poké Ball switched to at fallback_turn (e.g. \
         dusk or timer) to prevent Struggle KOs.";
    };
    int_opt "fallback_turn" 1 catch_b.max_turns "25"
      "Turn number at which to switch from ball to fallback_ball.";
    int_opt "fallback_ball_steps" (-catch_b.max_row) catch_b.max_row "-6"
      "First guess of the steps in the X-button Poké Ball carousel from ball \
       to fallback_ball, read as for ball_row.";
    int_opt "heal_pocket_steps" (-catch_b.pocket_bound) catch_b.pocket_bound "0"
      "Horizontal pocket steps from initial battle Bag pocket to Medicine.";
    int_opt "heal_row" 0 catch_b.max_row "0"
      "0-based row of the healing item in the Medicine pocket.";
    int_opt "full_restores" 0 catch_b.max_count "0"
      "Full Restores in the Bag: at half HP or less, the active Pokemon takes \
       one before a Max Potion (0: none).";
    int_opt "full_restore_row" 0 catch_b.max_row "5"
      "0-based row of Full Restore in the Medicine pocket.";
    int_opt "max_potions" 0 catch_b.max_count "0"
      "Max Potions in the Bag, used at half HP or less once the Full Restores \
       are gone (0: none).";
    int_opt "max_potion_row" 0 catch_b.max_row "4"
      "0-based row of Max Potion in the Medicine pocket.";
  ]

(* The fork's RoamingLegendaryRng: the static_rng action with a roamer target. *)

let max_cal_ball_row = 20

(* Per-save choices: the lead whose Repel keeps Route 7 off but lets the roamer meet it, and
   the row of the ball a miss is caught with (the shiny gets no ball). *)
let save_options : Run_options.declared list =
  [
    {
      key = "lead";
      value = Text;
      presence = Optional;
      doc =
        "party member of level 23 to 50 that 00-celio-west puts first, so a \
         Repel keeps Route 7's wild Pokemon off but not the roamer (species \
         slug; default pidgeotto, the plan's)";
    };
    {
      key = "cal_ball_row";
      value = Int_range (0, max_cal_ball_row);
      presence = Optional;
      doc =
        "0-based Poké Balls pocket row of the Master Ball that catches a \
         missed roamer for calibration; a shiny gets no ball (default: found \
         by name)";
    };
    Frlg_actions.Calibration_candies.declared;
  ]

let roaming_rng
    (program :
      id:string ->
      name:string ->
      category:Descriptor.category ->
      description:string ->
      dir:string ->
      backends:Descriptor.backend list ->
      ?options:Run_options.declared list ->
      unit ->
      Descriptor.t) ~fly_slot ~attempts ~trainer_ids =
  program ~id:"frlg.roaming_rng" ~name:"Roaming RNG"
    ~category:Descriptor.Shiny_hunting
    ~description:
      "Finds a shiny roaming legendary by timing the game's random numbers."
    ~dir:"rng/roaming"
    ~backends:[ Descriptor.Mgba; Switch ]
    ~options:
      (Frlg_actions.Static_targets.roamer_target_declared :: attempts
       :: fly_slot :: save_options
      @ trainer_ids)
    ()

(* The catch's catcher, trained on its own (frlg.roamer_catcher): run it, or
   keep a trained Haunter in the party, before the catch. *)
let catcher
    (program :
      id:string ->
      name:string ->
      category:Descriptor.category ->
      description:string ->
      dir:string ->
      backends:Descriptor.backend list ->
      ?options:Run_options.declared list ->
      unit ->
      Descriptor.t) ~fly_slot =
  program ~id:"frlg.roamer_catcher" ~name:"Roamer Catcher"
    ~category:Descriptor.Farming
    ~description:
      "Trains a level 100 Haunter with Mean Look to catch a roaming legendary."
    ~dir:"rng/roamer_catcher"
    ~backends:[ Descriptor.Mgba; Switch ]
    ~options:[ fly_slot ] ()

let programs program ~fly_slot ~attempts ~trainer_ids =
  [
    roaming_rng program ~fly_slot ~attempts ~trainer_ids;
    catcher program ~fly_slot;
  ]

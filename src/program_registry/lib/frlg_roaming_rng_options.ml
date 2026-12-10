(* The fork's RoamingLegendaryRng: the static_rng action with a roamer target. *)

let program
    (program :
      id:string ->
      name:string ->
      category:Descriptor.category ->
      description:string ->
      dir:string ->
      backends:Descriptor.backend list ->
      ?options:Run_options.declared list ->
      unit ->
      Descriptor.t) ~fly_slot ~trainer_ids =
  program ~id:"frlg.roaming_rng" ~name:"Roaming RNG"
    ~category:Descriptor.Shiny_hunting
    ~description:
      "Finds a shiny roaming legendary by timing the game's random numbers."
    ~dir:"roaming_rng"
    ~backends:[ Descriptor.Mgba; Switch ]
    ~options:
      (Frlg_actions.Static_targets.roamer_target_declared :: fly_slot
     :: trainer_ids)
    ()

(* The fork's EggRng: the egg_rng action, held phase then pickup phase. *)

let attempts : Run_options.declared =
  {
    key = "attempts";
    value = Int_range (1, Frlg_actions.Wild_rng_plan.max_attempts);
    presence = Optional;
    doc =
      "pickup attempts, each a reset, the timed egg and its hatch (default: \
       the plan's)";
  }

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
      Descriptor.t) ~trainer_ids =
  program ~id:"frlg.egg_rng" ~name:"Egg RNG" ~category:Shiny_hunting
    ~description:
      "Hatches a shiny Day Care egg on Four Island by timing the game's random \
       numbers."
    ~dir:"egg_rng" ~backends:[ Mgba; Switch ] ~options:(attempts :: trainer_ids)
    ()

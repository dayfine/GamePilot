(* The fork's EggRng: the egg_rng action, held phase then pickup phase. *)

let attempts : Run_options.declared =
  {
    key = "attempts";
    value = Int_range (1, Frlg_actions.Wild_rng_plan.max_attempts);
    presence = Optional;
    doc =
      "resets 02-egg-held or 03-egg-pickup may use, most of the pickup's with \
       an egg to hatch (default: the plan's)";
  }

let held_save : Run_options.declared =
  {
    key = "held_save";
    value = One_of [ "yes"; "no" ];
    presence = Optional;
    doc =
      "the held phase saves on the commit rule (yes, the default) or only logs \
       it (no: a first console test that keeps the save)";
  }

let held_check : Run_options.declared =
  {
    key = "held_check";
    value = One_of [ "yes"; "no" ];
    presence = Optional;
    doc =
      "after the held phase's save, hatch a test egg to confirm the held frame \
       (yes, about 24 min more) or leave that to the pickup's first eggs (no, \
       the default); held_save=no always hatches it";
  }

let compatibility : Run_options.declared =
  {
    key = "compatibility";
    value = One_of [ "low"; "medium"; "high" ];
    presence = Optional;
    doc =
      "the Day Care man's words for the pair (default: the species' row, or \
       the plan's)";
  }

let parent_ivs : Run_options.declared =
  {
    key = "parent_ivs";
    value = Text;
    presence = Optional;
    doc =
      "the parent left with the Ditto: its IVs as HP/Atk/Def/SpA/SpD/Spe \
       (without them: the plan's own for its species, the game's for an \
       in-game trade at medium compatibility, else inherited stats free)";
  }

let parent_slot : Run_options.declared =
  {
    key = "parent_slot";
    value = Text;
    presence = Optional;
    doc =
      "where the parent is kept, as BOX/POS (position 0-29), when that is not \
       its living-dex slot: taken from there and put back there (an in-game \
       trade's Mr. Mime in Box 1)";
  }

let held_seed : Run_options.declared =
  {
    key = "held_seed";
    value = Text;
    presence = Optional;
    doc = "the held frame's seed (hex) 02-egg-held saved on, for 03-egg-pickup";
  }

(* Past the held search's widest range. *)
let max_held_advance = 100_000

let held_advance : Run_options.declared =
  {
    key = "held_advance";
    value = Int_range (0, max_held_advance);
    presence = Optional;
    doc = "the held frame's advance 02-egg-held saved on, for 03-egg-pickup";
  }

let aim : Run_options.declared =
  {
    key = "aim";
    value = One_of [ "single"; "pair" ];
    presence = Optional;
    doc =
      "pair (the default): an aim between two shiny pickup advances close \
       together, likelier per try, or the soonest shiny egg when there is no \
       such pair; single: always the soonest. Give 02 and 03 the same; 03 \
       follows the one 02 saved for";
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
      Descriptor.t) ~fly_slot ~trainer_ids =
  program ~id:"frlg.egg_rng" ~name:"Egg RNG" ~category:Shiny_hunting
    ~description:
      "Hatches a shiny Day Care egg on Four Island by timing the game's random \
       numbers."
    ~dir:"egg_rng" ~backends:[ Mgba; Switch ]
    ~options:
      (Frlg_actions.Egg_targets.parent_declared
     :: Frlg_actions.Egg_targets.species_declared
     :: Frlg_actions.Egg_targets.ditto_declared
     :: Frlg_actions.Egg_targets.deposit_as_declared :: compatibility
     :: parent_ivs :: parent_slot :: held_seed :: held_advance :: aim
     :: attempts :: held_save :: held_check :: fly_slot :: trainer_ids)
    ()

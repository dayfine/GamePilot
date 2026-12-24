(* The live pickup phase of EggRng (PokemonFRLG_EggRng.cpp): its steps on the
   console, and its target from the plan. *)

module EH = Frlg_rng.Egg_calibration_histories
module Steps = Egg_held_phase_steps

let ( let* ) = Result.bind

let target_of (plan : Egg_rng_plan.plan) (target : Egg_rng_plan.target) =
  let { Frlg_rng.Egg_target.held; pickup; _ } = target.egg in
  let* seed_values, seed_position =
    Egg_rng_plan.seed_window plan ~seed:pickup.seed
      ~radius:Egg_seed_id.seed_radius
  in
  let* _, calibrations = Egg_rng_plan.side_model plan EH.Pickup in
  Ok
    ( {
        Egg_pickup_phase.held_seed = held.seed;
        held_advance = held.advance;
        seed = pickup.seed;
        advance = pickup.advance;
        shiny_advances = target.egg.shiny_advances;
        seed_values;
        seed_position;
        rare_candies = plan.rare_candies;
      },
      calibrations )

(* The pickup Sweet Scent user: the second member from the end, past the egg.
   The fork's third from the end also skipped the held phase's pond catch,
   which 02-pond-catch-to-box now stores in the PC; the fork's count picked the
   Fly user and flew instead. *)
let scent_from_last = 1

let reset_and_pickup ~log ~reset_mode ~started plan target calibrations =
  let* t = Egg_rng_plan.timings plan target EH.Pickup calibrations in
  Rng_reset.reset_and_submit ~log reset_mode
    (Wild_rng_steps.title_presses t @ Egg_presses.pickup_presses t);
  started := Effects.now ();
  Ok ()

let end_man_lines ~log () =
  Menu_input.mash Wire.B Egg_presses.pickup_mash_ms;
  Menu_input.settle_back ~label:"egg rng pickup" ~log

let egg_slot ~log () =
  List.find_index (( = ) (Some Party_species.egg)) (Party_species.read_all ~log)
  |> Option.map succ

let live_game_steps ~log ~reset_mode ~party (plan : Egg_rng_plan.plan)
    (target : Egg_rng_plan.target) =
  let started = ref 0. in
  let entry = Steps.base_stats plan in
  let species = plan.species in
  {
    Egg_pickup_phase.reset_and_pickup =
      reset_and_pickup ~log ~reset_mode ~started plan target;
    end_man_lines = end_man_lines ~log;
    identify_seed =
      (* The egg is slot party + 1, so the catch reads party + 2. *)
      Steps.pond_seed_id ~log ~reset_mode
        ~walk:Egg_pond_walk.daycare_man_to_pond ~from_last:scent_from_last
        ~party:(party + 1) ~started plan ~seed:target.egg.pickup.seed
        ~advance:target.egg.pickup.advance;
    return_to_man = Egg_pond_walk.return_to_man ~log;
    egg_slot = egg_slot ~log;
    hatch = Steps.hatch ~log plan;
    read_egg = (fun slot -> Steps.read_egg ~log ~species ~slot ());
    candies = Rng_candy_refinement.live_game_steps ~log ~species;
    egg_search = Steps.egg_search ~log plan entry;
    indistinguishable = Steps.indistinguishable plan entry;
    show_counters = Steps.show_counters plan plan.pickup_offsets;
    log;
  }

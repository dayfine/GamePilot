(** The ["egg_rng"] game action's plan: the options of
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp] as plan args,
    except that the held and pickup seeds and advances are searched for in two
    advance ranges ({!Egg_aim}; a shiny egg needs only its PID). The parents'
    IVs ({!Egg_parent_ivs}) serve the held and pickup checks' egg search, as the
    fork's. Sound Mono, button mode Help. *)

(** Where the run starts: the fork's [STARTING_POINT]. *)
type phase =
  | Prep
      (** Across the Day Care lady's counter just after the drop-off: 254 steps
          in the house ({!Daycare_step_route.house_route}), and the plan saves
          at (4, 6) facing north. *)
  | Held
      (** That save, one step short of the egg roll: the timed Down onto the mat
          makes the egg ({!Egg_held_phase}). *)
  | Pickup  (** The save holds that egg: the timed talk takes it, then hatch. *)
  | Hatch
      (** The party holds an egg, at the man (16, 14) on the bike: ride the step
          route's lap until it hatches ({!Egg_hatch_ride}). GamePilot's own,
          untimed. *)

type plan = {
  phase : phase;
  species : string;  (** The egg's species, for logs and kept frames. *)
  compatibility : Frlg_rng.Egg_search.compatibility;
      (** The fork's [COMPATIBILITY], from the man's words. *)
  tid : int;
  sid : int;
  seeds : string;  (** Seed table under [src/games/pokemon/frlg/assets/]. *)
  boot_offset_ms : int;
  seed_shift : int;
  held_offsets : Frlg_rng.Egg_calibration.side;
      (** The held side's own boot and in-game offsets (["held_boot_offset_ms"],
          ["held_ingame_offset"], default 0), on top of the console's boot
          offset: what its misses taught ({!Frlg_rng.Egg_calibration}). *)
  pickup_offsets : Frlg_rng.Egg_calibration.side;
      (** Likewise for the pickup (["pickup_boot_offset_ms"],
          ["pickup_ingame_offset"]). *)
  frame_model : string;  (** ["mgba"] or ["switch"]. *)
  held_advances : int * int;  (** The held search's [min, max]. *)
  pickup_advances : int * int;  (** The pickup search's [min, max]. *)
  held_seed : int option;
      (** ["held_seed"] ({!Egg_seed_pin}); with ["held_advances"] [[n, n]], the
          held frame a save already holds. *)
  pickup_seed : int option;  (** ["pickup_seed"] ({!Egg_seed_pin}). *)
  attempts : int;  (** Pickup attempts; the held phase's resets. *)
  prep_steps : int;
      (** The prep's steps ({!Daycare_step_route.prep_steps} unless the plan
          says; more checks that an egg comes at all, untimed). *)
  after_prep : bool;
      (** The prep starts at its own end (an earlier prep's save): it rides on,
          {!Daycare_step_route.route_on}. *)
  held_commit : Egg_held_phase_types.commit;
      (** What the held phase does on the commit rule ({!Egg_commit_option}). *)
  held_unverified : bool;
      (** The pickup's held frame is 02's saved one and no test egg named it
          ({!Egg_held_handoff.with_held_commit}): the pickup's eggs check it.
          Decoded as [false]. *)
  hatch_steps : int;
      (** The hatch phase's step limit ({!Egg_hatch_ride.default_max_steps}
          unless the plan says). *)
  rare_candies : int;
      (** Rare Candies a seed ID or egg search may feed (["rare_candies"],
          default 5): the fork's MAX_RARE_CANDIES. *)
  iv_candies : int;
      (** GamePilot's own (["iv_candies"], default 0): above 0, the held phase's
          first hatched egg has its IVs read with up to this many Rare Candies
          ({!Egg_iv_read}) and the phase ends there. *)
  parents : Frlg_rng.Egg_search.parents option;
      (** The Day Care parents' IVs (["parent_a_ivs"], ["parent_b_ivs"]): the
          fork's [PARENT_A] and [PARENT_B]. [None]: inherited stats free. *)
  aim : Egg_aim.t;
      (** The soonest shiny egg, or an aim between two (option ["aim"], ranges
          ["pair"]; {!Egg_aim}). *)
}
(** Decoded arguments for one ["egg_rng"] action. *)

type target = {
  egg : Frlg_rng.Egg_target.t;
  held_timings : Frlg_rng.Rng_timings.t;
  pickup_timings : Frlg_rng.Rng_timings.t;
}
(** The shiny egg aimed at and each phase's waits. *)

val max_rare_candies : int
(** 999: a bag stack's most, the cap on ["rare_candies"] and ["iv_candies"]. *)

val prep_route :
  after_prep:bool -> steps:int -> (Daycare_step_route.move list, string) result
(** The prep's moves: {!Daycare_step_route.house_route} for
    {!Daycare_step_route.prep_steps}, [route] for another count, or [route_on]
    after an outdoor prep. *)

val hunt_kind : Json_field.obj -> Hunt_defaults.kind option
(** The hunt the args' ["phase"] is: the held or the pickup step. [None] for the
    prep and the hatch, which try nothing, and for a phase that does not read.
*)

val decode :
  ?options:Run_options.t ->
  ?fallback:Wild_rng_plan.trainer_ids ->
  ?default_frame_model:string ->
  Json_field.obj ->
  (plan, Pokemon_engine.Failure.cause) result
(** Decodes ["phase"], ["compatibility"], {!Egg_commit_option}'s, the prep's
    ["steps"] and ["after_prep"], the hatch's ["max_steps"], the parents' IVs,
    the two ["*_advances"] ([[min, max]]) and ["*_seed"] pins, the two sides'
    offsets, ["egg_species"], and the rest as ["gift_rng"]. *)

val apply_calibration : Frlg_rng.Switch_rng_calibration.entry -> plan -> plan
(** The console's boot offset and seed shift. No learned in-game offset: the
    egg's two walks are their own press sequences, and a static talk's offset of
    hundreds of advances can push the held advance below zero. *)

val seed_delay : plan -> (int -> int option, string) result
(** The seed table's delay (ms) of a seed's first row, [None] when the table
    lacks it: what {!Frlg_rng.Egg_calibration.of_hit} reads seed misses with. *)

val seed_window :
  plan -> seed:int -> radius:int -> (int list * int, string) result
(** The table's seeds [radius] rows each side of [seed]'s first row, and
    [seed]'s index among them: the fork's [SeedMatch] [seed_values] and
    [seed_position] ([SeedsDatabase::find_seed]). *)

val side_model :
  plan ->
  Frlg_rng.Egg_calibration_histories.frame ->
  ( Frlg_rng.Rng_timings.frame_model * Frlg_rng.Rng_timings.calibrations,
    string )
  result
(** The frame model with the console's and the side's boot offsets, and the
    side's own calibrations: the fork's [HELD_CALIBRATION] or
    [PICKUP_CALIBRATION] from the UI. *)

val timings :
  plan ->
  target ->
  Frlg_rng.Egg_calibration_histories.frame ->
  Frlg_rng.Rng_timings.calibrations ->
  (Frlg_rng.Rng_timings.t, string) result
(** The side's waits with [calibrations] for its own: the fork's
    [prepare_timings] before each reset, on what
    {!Frlg_rng.Egg_calibration_histories.select} chose. *)

val target : plan -> (target, string) result
(** The egg [aim] picks over the seed table's seeds ({!Egg_aim.find}: the
    soonest shiny one in the two ranges, or a pair's aim), and its held and
    pickup waits. Deterministic: both phases aim at the same egg. *)

(** The ["egg_rng"] game action's plan: the options of
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp] as plan args,
    except that the held and pickup seeds and advances are searched for in two
    advance ranges ({!Frlg_rng.Egg_target}) and the parents' IVs are not taken
    (a shiny egg needs only its PID). Sound Mono, button mode Help. *)

(** Where the run starts: the fork's [STARTING_POINT]. *)
type phase =
  | Prep
      (** In the Day Care house just after the drop-off, a Max Repel second in
          the Items pocket: 254 steps, and the plan saves. *)
  | Held
      (** That save, one step short of the egg roll: the timed step makes the
          egg, out of the house; the plan walks to the man and saves. *)
  | Pickup  (** The save holds that egg: the timed talk takes it, then hatch. *)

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
  ingame_offset : int;
  frame_model : string;  (** ["mgba"] or ["switch"]. *)
  held_advances : int * int;  (** The held search's [min, max]. *)
  pickup_advances : int * int;  (** The pickup search's [min, max]. *)
  attempts : int;  (** Pickup attempts (the held phase makes one). *)
}
(** Decoded arguments for one ["egg_rng"] action. *)

type target = {
  egg : Frlg_rng.Egg_target.t;
  held_timings : Frlg_rng.Rng_timings.t;
  pickup_timings : Frlg_rng.Rng_timings.t;
}
(** The shiny egg aimed at and each phase's waits. *)

val decode :
  ?options:Run_options.t ->
  ?fallback:Wild_rng_plan.trainer_ids ->
  ?default_frame_model:string ->
  Json_field.obj ->
  (plan, Pokemon_engine.Failure.cause) result
(** Decodes ["phase"] (["prep"], ["held"] or ["pickup"]), ["compatibility"]
    (["low"], ["medium"], ["high"]; default low), ["held_advances"] (default
    [[600, 4000]]), ["pickup_advances"] (default [[2000, 6000]]),
    ["egg_species"], and the trainer IDs, seeds, offsets and attempts as
    ["gift_rng"] does. *)

val apply_calibration : Frlg_rng.Switch_rng_calibration.entry -> plan -> plan
(** The console's boot offset and seed shift, and the in-game offset it learned
    for a static talk ([Static_talk]), the nearest press sequence. *)

val target : plan -> (target, string) result
(** The soonest shiny egg over the seed table's seeds in the two ranges, and its
    held and pickup waits. Deterministic: both phases aim at the same egg. *)

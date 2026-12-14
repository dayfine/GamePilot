(** The ["egg_rng"] game action's plan: the options of
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp] as plan args,
    except that the held and pickup seeds and advances are searched for in two
    advance ranges ({!Frlg_rng.Egg_target}) and the parents' IVs are not taken
    (a shiny egg needs only its PID). Sound Mono, button mode Help. *)

(** Where the run starts: the save the phase loads (the fork's starting point
    option). *)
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
      (** How well the parents get along, from the Day Care man's words. *)
  tid : int;
      (** The trainer ID: the public number on the trainer card, 0..65535. *)
  sid : int;
      (** The secret ID, 0..65535; with [tid] it decides which PIDs are shiny.
      *)
  seeds : string;  (** Seed table under [src/games/pokemon/frlg/assets/]. *)
  boot_offset_ms : int;
      (** Console boot timing offset in ms on top of the frame model's fixed
          seed offset (from the console's calibration on Switch, else 0). *)
  seed_shift : int;
      (** What the save the reset boots from adds to every seed of [seeds]
          (16-bit, wrapping). 0 when not given. *)
  ingame_offset : int;
      (** Advances added to the in-game wait; 0 by default (see
          {!apply_calibration}). *)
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
(** Decodes ["phase"] (["prep"], ["held"], ["pickup"]), ["compatibility"]
    (default low), ["held_advances"] and ["pickup_advances"] ([[min, max]]),
    ["egg_species"], and IDs, seeds, offsets and attempts as ["gift_rng"]. *)

val apply_calibration : Frlg_rng.Switch_rng_calibration.entry -> plan -> plan
(** The console's boot offset and seed shift. No learned in-game offset: the
    egg's two walks are their own press sequences, and a static talk's offset of
    hundreds of advances can push the held advance below zero. *)

val target : plan -> (target, string) result
(** The soonest shiny egg over the seed table's seeds in the two ranges, and its
    held and pickup waits. Deterministic: both phases aim at the same egg. *)

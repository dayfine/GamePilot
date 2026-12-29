(** The FireRed static encounters the [frlg.static_rng] program times, by
    species: where each is and the trigger that starts it ({!Static_rng}). The
    run option [target] names one. Gifts are [frlg.gift_rng]'s
    ({!Gift_targets}).

    GamePilot's own table; the encounters are pret's (pokefirered
    [data/maps/<map>/scripts.inc]), their presses the fork's. *)

type t = {
  species : string;  (** The species slug, the option's value. *)
  level : int;  (** The level the game gives it. *)
  place : string;  (** Where it is, for the player. *)
  trigger : Static_encounter_presses.trigger;  (** How the encounter starts. *)
}
(** One target. *)

val all : t list
(** The birds, Mewtwo, Electrode, Snorlax, Ho-Oh, Lugia and Deoxys. *)

val roamers : t list
(** Raikou, Entei and Suicune: the roaming legendary Celio releases when given
    the Sapphire, one per save, by its starter. [frlg.roaming_rng]'s targets. *)

val ids : string list
(** Every target's species, in {!all}'s order: the option's values. *)

val target_declared : Run_options.declared
(** The [target] option as [frlg.static_rng] declares it: optional, one of
    {!ids}. *)

val roamer_ids : string list
(** {!roamers}' species. *)

val roamer_target_declared : Run_options.declared
(** The [target] option as [frlg.roaming_rng] declares it: one of {!roamer_ids}.
*)

val find : string -> t option
(** The target of this species, a static one or a roamer. *)

val describe : t -> string
(** ["snorlax (Route 12 or Route 16, woken by the Poke Flute)"]. *)

val of_species : string -> (t, string) result
(** {!find}; [Error] names every target for an unknown species. *)

val arg :
  options:Run_options.t ->
  where:string ->
  Json_field.obj ->
  (string * Static_encounter_presses.trigger option, string) result
(** An action's ["species"], and with ["species_option"] (a run option's key)
    that option's value when the run gives one, else the plan's species, which
    must be a target ({!of_species}): the species, and its trigger when
    ["species_option"] is given. *)

val stats_species : options:Run_options.t -> string -> string
(** The {!Frlg_rng.Base_stats} slug of this species in the run's game
    ({!Wild_rng_plan.version_of_options}): Deoxys is [deoxys-defense] in
    LeafGreen and [deoxys-attack] in FireRed; any other species is itself. *)

val hunt_kind : options:Run_options.t -> Json_field.obj -> Hunt_defaults.kind
(** [Roaming] when {!arg}'s trigger releases a roamer, else [Static], also for
    args that do not read. *)

val rng_target :
  log:(string -> unit) ->
  species:string ->
  chipper:Catch_chip_plan.chipper option ->
  Frlg_rng.Gift_target.t ->
  Rng_calibrated_steps.rng_target
(** The calibration's view of a static target; its catch policy has the plan's
    [chipper] worked out against the foe the target generates at its encounter's
    level ({!Catch_chip_plan.apply}), unchanged with none. *)

val miss_catch :
  log:(string -> unit) ->
  species:string ->
  chipper:Catch_chip_plan.chipper option ->
  catch_mode:Wild_rng_plan.catch_mode ->
  Pokemon_catch.Catch_state.policy ->
  Pokemon_catch.Catch_state.policy
(** The policy a miss is caught with for its timing sample, chipped too when the
    plan's catch is [Throw_only]. The miss's stats are unknown: the chips are
    worked out for 0 IVs and a neutral nature, so one whose nature lowers a
    defence takes a little more than reckoned. *)

val check_misses_found :
  where:string ->
  catch_misses:bool ->
  visual_shiny_check:bool ->
  (unit, string) result
(** An error when the plan leaves its misses uncaught but has no
    [visual_shiny_check], which finds them. *)

val read_shiny_ball_row :
  where:string ->
  cal_ball_row:int option ->
  park_on_shiny:bool ->
  Json_field.obj ->
  (int option, string) result
(** Reads ["shiny_ball_row": "cal"]: the shiny's catch throws the [cal_ball_row]
    ball (the plan's by name without one). An error with [park_on_shiny], which
    catches nothing. *)

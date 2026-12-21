(** The ["gift_rng"] game action: timed Method 1 gift claims (Celadon Game
    Corner prizes, and the gifts {!Gift_dialog} lists: the Saffron Dojo's
    Hitmons, Cinnabar Lab's revived fossils, Lapras, Eevee) with Summary
    {!Frlg_readers.Shiny_star} confirmation.

    Searches targets with {!Frlg_rng.Gift_target}, presses the claim's
    {!Gift_dialog} (ported from the fork's
    [Programs/RngManipulation/PokemonFRLG_BlindNavigation.cpp]) and moves the
    Switch offsets after each miss with {!Gift_calibration}. *)

type plan = {
  species : string;  (** The gift species to claim shiny, e.g. ["scyther"]. *)
  dialog : Gift_dialog.t;
      (** How the gift is received: its presses and in-game timing. *)
  prize_row : int;
      (** Zero-based row in the Celadon Game Corner prize list (0..4; Scyther is
          3 in FireRed), read by the {!Gift_dialog.Prize_counter} only; 0 for
          the other dialogs. *)
  tid : int;  (** Trainer ID, 0..65535. *)
  sid : int;  (** Secret ID, 0..65535. *)
  seeds : string;
      (** Seed table filename under [src/games/pokemon/frlg/assets/]. *)
  boot_offset_ms : int;  (** Console boot timing offset in ms (0 by default). *)
  seed_shift : int;  (** Wrapping 16-bit seed shift (0 by default). *)
  ingame_offset : int;
      (** Advances added to the in-game wait (-99..99, 0 by default). *)
  frame_model : string;  (** ["mgba"] or ["switch"]. *)
  min_advance : int;  (** Minimum RNG advance searched. *)
  max_advance : int;  (** Maximum RNG advance searched. *)
  attempts : int;  (** Maximum reset attempts (1..99, default 1). *)
  max_rare_candies : int;
      (** Rare Candies a Switch miss may use ({!Calibration_candies}). *)
  min_seed_ms : int;
      (** Seeds timed before this (table ms, default 0) are not targeted: on
          LeafGreen on the Switch a title A before about 31.5 s brings the load
          menu up late, and the CONTINUE A after the title's hold is lost. *)
}
(** Decoded arguments for one ["gift_rng"] action. *)

type game_steps = {
  claim_prize : unit -> bool;
      (** Hard-resets, executes the timed claim presses of the plan's dialog,
          mashes B past the nickname, and settles back to the overworld; an egg
          ({!Gift_dialog.is_egg}) is then hatched on the bike
          ({!Egg_hatch_ride.water_labyrinth}). Returns [true] if the claim
          sequence completed (and the egg hatched). *)
  shiny_at : int -> bool;
      (** Checks party slot [slot] (1-based) for the Summary shiny star. *)
  log : string -> unit;  (** Logs progress messages. *)
  show_counters : Wire.Watch.counter list -> unit;
      (** Publishes live [watch.counters] updates to the watch page. *)
}
(** What {!run} reads and does in the game. *)

(** How {!run} ended. *)
type end_ =
  | Shiny  (** The claimed gift showed the shiny star on Summary page 1. *)
  | Not_shiny  (** All attempts claimed a non-shiny Pokémon. *)
  | Claim_failed  (** The timed prize-claim sequence failed to complete. *)
  | Party_full
      (** The party already has 6 members, leaving no room for the gift. *)

type outcome = {
  end_ : end_;  (** Final outcome of the gift RNG attempt loop. *)
  attempts : int;  (** Number of reset attempts executed. *)
}
(** Outcome of {!run}. *)

val decode :
  ?options:Run_options.t ->
  ?fallback:Wild_rng_plan.trainer_ids ->
  ?default_frame_model:string ->
  Json_field.obj ->
  (plan, Pokemon_engine.Failure.cause) result
(** Decodes a ["gift_rng"] action. With ["species_option"] (a run option's key),
    the species is that option's value or ["species"], and its dialog and prize
    row come from {!Gift_targets}; without it, from ["dialog"] (default
    ["prize_counter"]) and ["prize_row"]. *)

val decode_non_shiny :
  ?options:Run_options.t ->
  Json_field.obj ->
  (string * Gift_dialog.t * int, Pokemon_engine.Failure.cause) result
(** Decodes only the species, dialog and prize row of a ["gift_rng"] action,
    without requiring [tid], [sid] or RNG parameters. *)

val apply_calibration : Frlg_rng.Switch_rng_calibration.entry -> plan -> plan
(** Applies a persisted per-console Switch calibration entry to [plan]: its boot
    offset, seed shift and the in-game offset of the plan's dialog (else the
    prize counter's, else 0). *)

val target :
  ?csf_offset:float -> plan -> (Frlg_rng.Gift_target.t, string) result
(** Reads the seed table and searches for the soonest shiny Method 1 gift target
    in [plan.min_advance .. plan.max_advance], timed with {!Gift_dialog.timing}
    of [plan.dialog], with [csf_offset] as {!Frame_model_calibration} takes it
    (default: the parity one). *)

val dialog_presses :
  dialog:Gift_dialog.t ->
  prize_row:int ->
  Frlg_rng.Rng_timings.t ->
  Wire.command list
(** From the reset: {!Wild_rng_steps.title_presses}, then {!Gift_dialog.presses}
    for [dialog]. *)

val blind_presses : prize_row:int -> Frlg_rng.Rng_timings.t -> Wire.command list
(** {!dialog_presses} for {!Gift_dialog.Prize_counter}: from the reset to the A
    on YES that claims the prize in row [prize_row] at the target advance. *)

val live_game_steps :
  log:(string -> unit) ->
  ?reset_mode:Rng_reset.mode ->
  ?persistence:Rng_miss_calibration.persistence ->
  plan ->
  Frlg_rng.Gift_target.t ->
  game_steps
(** Live {!game_steps} that recompute {!target} before each attempt and, on
    Switch, read each miss ({!Rng_miss_calibration}), move the next attempt's
    offsets with {!Gift_calibration} and persist them to [persistence] (none:
    not persisted). *)

val run : game_steps -> attempts:int -> party:int -> outcome
(** Runs up to [attempts] timed gift claims, stopping as soon as the newly
    claimed Pokémon in slot [party + 1] shows the shiny star. *)

val failure_code : end_ -> string option
(** [None] for {!Shiny}; a short machine code for every failure end. *)

val message : outcome -> string
(** Human-readable summary of [outcome]. *)

(** The ["gift_rng"] game action: timed Method 1 gift claims (Celadon Game
    Corner prizes, and the gifts {!Gift_dialog} lists: the Saffron Dojo's
    Hitmons, Cinnabar Lab's revived fossils, Lapras, Eevee) with Summary
    {!Frlg_readers.Shiny_star} confirmation.

    Reuses {!Frlg_rng.Gift_target} for shiny target search,
    {!Frlg_rng.Switch_rng_calibration} for Switch console offsets,
    {!Wild_rng_steps.title_presses} for the reset/title/continue sequence,
    {!Wild_rng_steps.shiny_at} to confirm the shiny star in party slot 6, and
    {!Gift_calibration} (the rolling calibrator wild RNG uses) to move the
    offsets after each miss.

    The claim's blind presses after the title are its {!Gift_dialog}'s, ported
    from the fork's Programs/RngManipulation/PokemonFRLG_BlindNavigation.cpp
    gift collections, with GamePilot's recap lead and 2 s floor before the timed
    A ({!Frlg_rng.Rng_timings.gift_min_wait_ms}). *)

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
}
(** Decoded arguments for one ["gift_rng"] action. *)

type game_steps = {
  claim_prize : unit -> bool;
      (** Hard-resets, executes the timed claim presses of the plan's dialog,
          mashes B past the nickname, and settles back to the overworld. Returns
          [true] if the claim sequence completed. *)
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
(** Decodes ["species"], the dialog, optional ["tid"], ["sid"], ["seeds"],
    ["seed_shift"], ["ingame_offset"], ["frame_model"] (defaults to
    [default_frame_model], itself ["mgba"]), ["advances"], and ["attempts"].

    The dialog: with ["species_option"] (a run option's key, ["target"] in the
    [frlg.gift_rng] plan), the species is that option's value when the run gives
    one, else ["species"], and must be one of {!Gift_targets}, whose dialog and
    prize row it takes ([bad_args] for an unknown species, naming the gifts).
    Without it, ["dialog"] ({!Gift_dialog.to_string}'s words, default
    ["prize_counter"]), and for the prize counter ["prize_row"] (int or decimal
    string 0..4). *)

val apply_calibration : Frlg_rng.Switch_rng_calibration.entry -> plan -> plan
(** Applies a persisted per-console Switch calibration entry to [plan]: its boot
    offset and seed shift, and the in-game offset of the plan's dialog
    ({!Gift_dialog.press_sequence}; a dialog that has learned none takes the
    prize counter's, and 0 when that has none too). *)

val target :
  ?csf_offset:float -> plan -> (Frlg_rng.Gift_target.t, string) result
(** Reads the seed table and searches for the soonest shiny Method 1 gift target
    in [plan.min_advance .. plan.max_advance], timed with {!Gift_dialog.timing}
    of [plan.dialog], with [csf_offset] as {!Wild_rng_plan.calibrated_model}
    takes it (default: the parity one). *)

val dialog_presses :
  dialog:Gift_dialog.t ->
  prize_row:int ->
  Frlg_rng.Rng_timings.t ->
  Wire.command list
(** From the reset: {!Wild_rng_steps.title_presses}, then {!Gift_dialog.presses}
    for [dialog]. *)

val blind_presses : prize_row:int -> Frlg_rng.Rng_timings.t -> Wire.command list
(** From the reset: {!Wild_rng_steps.title_presses}, up to 5 s for the save's
    recap to end (taken from the wait before the claim, so the claim's frame
    does not move, but never from its last 2 s, which the YES/NO needs to show),
    then talking to the prize clerk, opening the prize list, scrolling
    [prize_row] rows down, selecting the prize, waiting the remaining in-game
    delay, and pressing A on YES to claim the gift at the target advance:
    {!dialog_presses} for {!Gift_dialog.Prize_counter}. *)

val live_game_steps :
  log:(string -> unit) ->
  ?reset_mode:Rng_reset.mode ->
  ?persistence:Rng_miss_calibration.persistence ->
  plan ->
  Frlg_rng.Gift_target.t ->
  game_steps
(** Live {!game_steps} that recompute {!target} before each attempt and, on
    Switch ([plan.frame_model = "switch"]), read Summary Page 1 & Page 2 on
    misses, report the miss distance via {!Rng_miss_calibration}, set the next
    attempt's offsets with {!Gift_calibration} (the rolling mean wild RNG uses,
    as the fork's gift program), and persist the change to [persistence] (the
    run's console's entry; none: not persisted). *)

val run : game_steps -> attempts:int -> party:int -> outcome
(** Runs up to [attempts] timed gift claims, stopping as soon as the newly
    claimed Pokémon in slot [party + 1] shows the shiny star. *)

val failure_code : end_ -> string option
(** [None] for {!Shiny}; a short machine code for every failure end. *)

val message : outcome -> string
(** Human-readable summary of [outcome]. *)

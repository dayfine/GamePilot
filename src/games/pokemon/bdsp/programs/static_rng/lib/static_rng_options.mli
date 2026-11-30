(** Validated run options for the [bdsp.static_rng] static legendary RNG
    program.

    GamePilot's own option decoder over {!Run_options}, mapping CLI keys
    ([target], [shiny], [delay_ms], [advance_offset], [trigger_model],
    [max_attempts], [seed_timeout_s], [max_advance], [start]) into typed
    parameters for {!Static_rng_workflow}. *)

(** Which shiny class a target advance must satisfy. *)
type shiny_filter =
  | Any  (** Accept either star or square shiny. *)
  | Star  (** Accept only star shiny. *)
  | Square  (** Accept only square shiny. *)
  | Include_non_shiny
      (** Accept any advance (including non-shiny) for calibration. *)

type t = {
  target : Bdsp_rng.Static_targets.t;
      (** Static legendary encounter descriptor (default Kyogre). *)
  shiny : shiny_filter;  (** Required shiny class (default {!Any}). *)
  delay_ms : int;
      (** Calibration offset in ms added to the timed confirm press under the
          [reset] trigger model (default 200). It does not move a [continuous]
          confirm; a positive value only opens the cry dialog that much earlier.
      *)
  advance_offset : int;
      (** Signed correction to advances consumed after confirm, a manual
          override added under either trigger model. The continuous delays
          ([Static_targets.advances_after_chamber_confirm], 85/87) are fitted
          with offset 0, so an offset calibrated on the reset model does not
          carry over: a continuous run passes 0 unless it calibrates its own. *)
  trigger_model : Bdsp_blink_rng.Static_trigger_model.t;
      (** Which timeline the confirm is counted on (default [Reset]). *)
  max_attempts : int;
      (** Maximum soft-reset attempts before stopping (default 20). *)
  seed_timeout_s : int;
      (** Maximum seconds to wait for [0PK] seed recovery per attempt (default
          600). *)
  max_advance : int;
      (** Latest absolute advance a target may lie at (default 2500, at most
          3500): the pre-chamber seed check rejects a seed with no matching
          advance by then, and the in-chamber search (first plan and the re-plan
          after the final re-anchor) never plans past it. *)
  reload_save : bool;  (** Reload the last save before the first attempt. *)
}
(** Decoded and validated configuration for one [bdsp.static_rng] run. *)

val accept_pokemon : shiny_filter -> Bdsp_rng.Static_encounter.pokemon -> bool
(** [true] when [pokemon.shiny] matches the requested {!shiny_filter}. *)

val of_run_options : Run_options.t -> (t, string) result
(** Decodes and validates [bdsp.static_rng] options from checked
    {!Run_options.t}. *)

val format_summary : t -> string
(** One-line summary of the active run configuration for startup logs. *)

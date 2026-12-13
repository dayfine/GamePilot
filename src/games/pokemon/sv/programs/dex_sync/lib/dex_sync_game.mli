(** SV Pokédex sync in Pokémon HOME: moves a contiguous range of HOME boxes into
    Scarlet or Violet's boxes backwards from Box 32, saves HOME, reopens the
    game, returns the boxes to their original HOME slots, and saves again; with
    [home_boxes], each range in turn in the same HOME session. HOME closes once,
    at the end. With [keep_in_game] the boxes stay in the game: one save, then
    HOME closes. A run that passes logs what it saw of each box it deposited
    ({!observation_lines}), for [gamepilot home-sync-plan --fold]. *)

type config = {
  game : Sv_actions.Game_choice.t;
  ranges : Pokemon_home.Box_sync.config list;
  after_deposit : Pokemon_home.Box_sync.after_deposit;
}
(** Parsed run options for one SV HOME dex sync run. *)

val action : string
(** The one game action dex-sync's plans may name: ["dex_sync_in_home"]. *)

val sv_game_boxes : int
(** 32, the number of PC boxes in Scarlet and Violet. *)

val config_of_options : Run_options.t -> (config, string) result
(** Parse and validate [game], the ranges ([home_start] and [box_count], or
    [home_boxes]) and [keep_in_game] from run options. *)

val observation_lines :
  config -> Pokemon_home.Box_observation.t list -> string list
(** The log lines of a sync's observations under the config's game
    ({!Home_living_index.Slot_audit_format.log_lines}). *)

val check_plan : Sv_engine.Plan.t -> (unit, string) result
(** Reject a plan whose events name anything but {!action} with no args. *)

val make :
  log:(string -> unit) ->
  picture:Wire.box ->
  templates:Pokemon_home.Home_bank.templates ->
  config ->
  Sv_engine.Game.t
(** The game callbacks for {!Sv_engine.Runner.run}. *)

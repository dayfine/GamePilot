(** SV Pokédex sync in Pokémon HOME: moves a contiguous range of HOME boxes into
    Scarlet or Violet's boxes backwards from Box 32, saves HOME, reopens the
    game, returns the boxes to their original HOME slots, saves again, and
    closes HOME. *)

type config = {
  game : Sv_actions.Game_choice.t;
  sync : Pokemon_home.Box_sync.config;
}
(** Parsed run options for one SV HOME dex sync run. *)

val action : string
(** The one game action dex-sync's plans may name: ["dex_sync_in_home"]. *)

val sv_game_boxes : int
(** 32, the number of PC boxes in Scarlet and Violet. *)

val config_of_options : Run_options.t -> (config, string) result
(** Parse and validate [game], [home_start], and [box_count] from run options.
*)

val check_plan : Sv_engine.Plan.t -> (unit, string) result
(** Reject a plan whose events name anything but {!action} with no args. *)

val make :
  log:(string -> unit) ->
  picture:Wire.box ->
  templates:Pokemon_home.Home_bank.templates ->
  config ->
  Sv_engine.Game.t
(** The game callbacks for {!Sv_engine.Runner.run}. *)

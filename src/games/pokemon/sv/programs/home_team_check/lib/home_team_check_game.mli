(** SV team check in Pokémon HOME: opens HOME on Scarlet or Violet and checks
    that the first row of a HOME box (91 when not given) holds the late-game SV
    team of [team.json], as a set ({!Pokemon_home.Team_check_session}). The team
    comes from PokemonSimulation's [data/games/sv/battles/team.json]. A team
    that does not match fails the checkpoint with the slots' report. GamePilot's
    own. *)

type config = {
  game : Sv_actions.Game_choice.t;  (** the game HOME connects to *)
  box : int;  (** the HOME box the team sits in *)
}
(** Parsed run options. *)

val action : string
(** The one game action the plans may name: ["check_team_in_home"]. *)

val box_key : string
(** ["box"]. *)

val default_box : int
(** 91. *)

val team_file : string
(** The team's file, repo-relative. *)

val load_team : unit -> (Pokemon_home.Team_check.team, string) result
(** Read and parse {!team_file}. *)

val config_of_options : Run_options.t -> (config, string) result
(** [game] and [box] ({!default_box} when not given). *)

val session_config : config -> Pokemon_home.Team_check_session.config
(** The box's first row, templates from every living-dex box. *)

val check_plan : Sv_engine.Plan.t -> (unit, string) result
(** Reject a plan whose events name anything but {!action} with no args. *)

val make :
  log:(string -> unit) ->
  picture:Wire.box ->
  templates:Pokemon_home.Home_bank.templates ->
  team:Pokemon_home.Team_check.team ->
  config ->
  Sv_engine.Game.t
(** The game callbacks for the SV checkpoint runner. *)

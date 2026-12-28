(** How an SV walk ends after its path ({!Sv_rules.Walk_args.until}): forward
    until a dialog box, on foot until a dialog box if one shows (else where the
    path ends), through a door, out of an area change's load, toward a Gym's
    icon into its door, pushing for a talk, into a battle, or with Orthworm in
    sight. The dialog end follows PokemonSV_WorldNavigation.cpp and the battle
    end AutoStoryTools.cpp; the others are GamePilot's own. *)

type game_steps = {
  walk : Story_walk.game_steps;  (** The walk's reads, presses and failures. *)
  race : Wire.command list -> stop:(Story_walk.screen -> bool) -> bool;
      (** {!Effects.race} over the walk's screen. *)
  battle_start : Battle_start.game_steps;  (** For ["end": "battle"]. *)
  orthworm : Orthworm_sight.game_steps;
      (** For ["end": "orthworm_in_sight"]. *)
  gym_icon : Gym_icon_push.game_steps;  (** For ["end": "gym_icon_door"]. *)
  objective_marker : Objective_marker_push.game_steps;
      (** For ["end": "objective_marker_shown"], ["objective_marker_near"] and
          ["titan_battle"]. *)
  retry_over_wild_battle :
    (unit -> (unit, Engine_run.Failure.cause) result) ->
    (unit, Engine_run.Failure.cause) result;
      (** A push for a talk, tried again after a wild battle that cut it. *)
  meet_wild_battle : unit -> (bool, Engine_run.Failure.cause) result;
      (** A wild battle's menu on screen met as the walk's [wild] says, [true]
          when there was one: for ["end": "dialog"]. *)
  off_overworld :
    unit -> (Sv_actions.Walk_interrupt.t, Engine_run.Failure.cause) result;
      (** What took the overworld away at the end: a wild battle met as the
          walk's [wild] says, or the talk: for ["end": "dialog_if_any"]. *)
  push_dodging :
    (stick:float * float -> ms:int -> (unit, Engine_run.Failure.cause) result)
    option;
      (** The stick held for [ms] or to a talk, turned round the wild Pokémon in
          the way: for ["end": "dialog_race"] of a walk that dodges, in mode
          ["directional"]. *)
  log : string -> unit;  (** One of the event's log lines. *)
}
(** What a walk's end reads and does in the game. *)

val talk_watch_ms : int
(** How long [Dialog_if_any] watches for a talk after the route (3 s). *)

val finish :
  game_steps ->
  Sv_rules.Walk_args.until option ->
  (unit, Engine_run.Failure.cause) result
(** The walk's end: nothing for [None], {!talk_watch_ms}'s watch for
    [Dialog_if_any], the stick held 20 s at most for a dialog box, the overworld
    after an [Area_change] waited 30 s. Fails as the end's own check does, or as
    [push_dodging] does. *)

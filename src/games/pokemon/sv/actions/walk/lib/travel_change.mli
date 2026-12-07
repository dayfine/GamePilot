(** How SV AutoStory gets the player from one travel to another
    ({!Sv_rules.Walk_args.travel}): Plus mounts Koraidon or Miraidon
    ({!Sv_actions.Story_input.mount}) or gets off
    ({!Sv_actions.Story_input.dismount}), pressed only when the main menu's ride
    row ({!Sv_readers.Ride_indicator}) shows the player travelling otherwise:
    the travel the checkpoint tracks ({!Sv_autostory.Story_checkpoint}) misses a
    ride the game ended. The fork (PokemonSV_AutoStoryTools.cpp) presses Plus
    first and reads the menu after. *)

type game_steps = {
  walk : Story_walk.game_steps;
  menu : Overworld_menu.game_steps;
  read_ride : unit -> Sv_readers.Ride_indicator.t option;
      (** {!Sv_readers.Ride_indicator.read} on a fresh frame, with the main menu
          open. *)
}
(** What a travel change reads and does in the game. *)

(** How a change ended. *)
type outcome =
  | Ready  (** The player travels as asked, or as tracked. *)
  | Talk_started
      (** A dialog box showed instead of the main menu (a talk or a scene the
          game started): nothing pressed after it, the box left on screen. A
          walk ends there, done. *)

val change :
  game_steps ->
  log:(string -> unit) ->
  from:Sv_rules.Walk_args.travel ->
  into:Sv_rules.Walk_args.travel ->
  (outcome, Engine_run.Failure.cause) result
(** Nothing when [from] and [into] are both on foot or both mounted (a ride and
    a dash, {!Sv_rules.Walk_args.mounted}); else Plus unless the menu shows the
    player already travels as [into]. A mount the game refuses (a dialog box) is
    closed and fails with [mount_refused]. *)

val dismount :
  game_steps -> log:(string -> unit) -> (unit, Engine_run.Failure.cause) result
(** A plan's [dismount] event: Plus unless the menu shows the player on foot,
    with 1.5 s after it, as recorded wire logs hold it; no Plus over a dialog
    box. *)

val unless_talk :
  (outcome, Engine_run.Failure.cause) result ->
  kept:'a ->
  (unit -> ('a, Engine_run.Failure.cause) result) ->
  ('a, Engine_run.Failure.cause) result
(** [next ()] after a [Ready] change; [kept] after [Talk_started]. *)

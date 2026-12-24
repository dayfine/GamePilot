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
      (** {!Sv_readers.Ride_indicator.read} on a fresh frame that shows the main
          menu too; [None] when no such frame comes (the menu closed). *)
  wild_battle : Walk_wild_battle.game_steps;
      (** A wild battle that began as X opened the main menu, met as the walk's
          [wild] says before the menu is opened again. *)
}
(** What a travel change reads and does in the game. *)

(** How a change ended. *)
type outcome =
  | Ready  (** The player travels as asked, or as tracked. *)
  | Talk_started
      (** A dialog box showed instead of the main menu (a talk or a scene the
          game started): nothing pressed after it, the box left on screen. A
          walk ends there, done. *)

(** How the player travels before a change, as the checkpoint tracks it. *)
type tracked =
  | Known of Sv_rules.Walk_args.travel
      (** As the event just before left the player: a walk, a fly, a dismount,
          or the checkpoint's start (on foot). *)
  | Maybe_mounted
      (** A walk left the player mounted and other events ran since: a battle, a
          scene or a load may have ended the ride. *)

val after_other_event : tracked -> tracked
(** [Maybe_mounted] for a mounted [Known], else unchanged: what any event but a
    walk leaves tracked. *)

val change :
  game_steps ->
  log:(string -> unit) ->
  wild:Sv_rules.Walk_args.wild ->
  from:tracked ->
  into:Sv_rules.Walk_args.travel ->
  (outcome, Engine_run.Failure.cause) result
(** Nothing when [from] is known and as mounted as [into]; else Plus unless the
    menu shows the player as [into] (a row not read, or the menu gone before it
    was, trusts [from]). A refused mount fails with [mount_refused]; a wild
    battle in the menu's place is met as [wild] says. *)

val dismount :
  game_steps -> log:(string -> unit) -> (unit, Engine_run.Failure.cause) result
(** A plan's [dismount] event: Plus unless the menu shows the player on foot (a
    ride row that reads neither counts as riding, as the plan has it), with 1.5
    s after it, as recorded wire logs hold it; no Plus over a dialog box; a wild
    battle in the menu's place is fought with no move slot. *)

val unless_talk :
  (outcome, Engine_run.Failure.cause) result ->
  kept:'a ->
  (unit -> ('a, Engine_run.Failure.cause) result) ->
  ('a, Engine_run.Failure.cause) result
(** [next ()] after a [Ready] change; [kept] after [Talk_started]. *)

val after_walk :
  (from:tracked ->
  into:Sv_rules.Walk_args.travel ->
  (outcome, Engine_run.Failure.cause) result) ->
  walked:Sv_rules.Walk_args.travel ->
  into:Sv_rules.Walk_args.travel ->
  (tracked, Engine_run.Failure.cause) result
(** A walk's end: [change] from how it [walked] into [into]; [Known into], or
    [Known walked] after [Talk_started]. *)

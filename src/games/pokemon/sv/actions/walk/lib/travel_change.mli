(** How SV AutoStory gets the player from one travel to another
    ({!Sv_rules.Walk_args.travel}): Plus mounts Koraidon or Miraidon
    ({!Sv_actions.Story_input.mount}) or gets off
    ({!Sv_actions.Story_input.dismount}). Not the fork's
    (PokemonSV_AutoStoryTools.cpp), which presses Plus and then opens the main
    menu to read whether the ride is on: the checkpoint tracks the travel
    instead ({!Sv_autostory.Story_checkpoint}), and reads the menu
    ({!Sv_readers.Ride_indicator}) only to mount again after an interrupt
    ({!remount}).

    A mount the game refuses shows a dialog box right after Plus instead (the
    Blueberry Academy bridge, "在這裡無法騎上故勒頓！", console A, Scarlet, 2026-12-05): it
    is closed and the change fails with [mount_refused]. *)

val change :
  Story_walk.game_steps ->
  log:(string -> unit) ->
  from:Sv_rules.Walk_args.travel ->
  into:Sv_rules.Walk_args.travel ->
  (unit, Engine_run.Failure.cause) result
(** Nothing when [from] and [into] are both on foot or both mounted (a ride and
    a dash, {!Sv_rules.Walk_args.mounted}); else Plus:
    {!Sv_actions.Story_input.mount} (then a dialog box
    ({!Sv_readers.Dialog_box.read}, as the [talk] built-in reads it) is the game
    refusing the ride: closed with B mashed until the overworld, 10 s at most,
    and [mount_refused], named by [steps]' [failed]) or
    {!Sv_actions.Story_input.dismount} (1.2 s, the wait 02.02's and 02.03's
    recorded wire logs hold). *)

val dismount : Story_walk.game_steps -> log:(string -> unit) -> unit
(** A plan's [dismount] event: {!Sv_actions.Story_input.dismount} with 1.5 s
    after Plus, the wait 02.05's recorded wire log holds for its dismount at the
    Olive Roll NPC. *)

type game_steps = {
  walk : Story_walk.game_steps;
  open_menu : unit -> (unit, Engine_run.Failure.cause) result;
      (** {!Overworld_menu.open_menu}. *)
  read_ride : unit -> Sv_readers.Ride_indicator.t option;
      (** {!Sv_readers.Ride_indicator.read}, with the main menu open. *)
  back_to_overworld : unit -> (unit, Engine_run.Failure.cause) result;
      (** {!Overworld_menu.back_to_overworld}. *)
}
(** What {!remount} reads and does in the game. *)

val remount :
  game_steps -> log:(string -> unit) -> (unit, Engine_run.Failure.cause) result
(** A mounted walk after an interrupt (a wild battle, a call): the main menu
    opened, its ride row read ({!Sv_readers.Ride_indicator}, up to three reads
    300 ms apart), back to the overworld, then Plus
    ({!Sv_actions.Story_input.mount}, a refusal failing as {!change}'s) only
    when the row shows the player on foot. A ride row read as riding, or not
    read at all, presses nothing. The interrupt need not have dismounted the
    player: a fled or won battle keeps the ride, but a gate or a cutscene the
    walk ran into may not. *)

val menu_game_steps :
  walk:Story_walk.game_steps ->
  menu:Overworld_menu.game_steps ->
  read_ride:(unit -> Sv_readers.Ride_indicator.t option) ->
  game_steps
(** {!remount}'s steps: the menu opened with {!Overworld_menu.open_menu} and
    left with B every second ({!Overworld_menu.back_to_overworld}). *)

val restore :
  game_steps ->
  log:(string -> unit) ->
  by:Sv_rules.Walk_args.travel ->
  (unit, Engine_run.Failure.cause) result
(** After an interrupt of a walk [by] that travel: {!remount} when it is mounted
    ({!Sv_rules.Walk_args.mounted}), else nothing. *)

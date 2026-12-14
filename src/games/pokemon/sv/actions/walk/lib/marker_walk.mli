(** A walk's ["end": "marker_reached"]: forward at the map's marker until it is
    reached, ported from Programs/AutoStory/PokemonSV_AutoStoryTools.cpp's
    [overworld_navigation] as the fork's markers call it (checkpoint 93,
    PokemonSV_AutoStory_Segment_35.cpp: [STOP_MARKER], [DIRECTIONAL_ONLY], the
    stick forward, 40 s, a realign every 20 s). The stick holds forward in
    {!hold_ms} pieces, the player realigned (the map opened and closed, which
    turns the player to the marker, then L) after each; a dialog box fails it, a
    wild battle is met, then the player realigned and the marker looked for.
    Where it differs: the fork reads an arrival icon at the top of the frame;
    this takes the marker gone from the minimap
    ({!Sv_readers.Minimap_destination_marker}) for {!gone_ms} on the overworld
    as reached, the game removing a marker the player reaches. And the fork's
    recovery when the player stands still
    ([handle_when_stationary_in_overworld]) is not ported: such a walk fails at
    its time limit. *)

type frame = {
  overworld : bool;  (** {!Sv_readers.Overworld.shown}. *)
  dialog : bool;  (** A dialog box. *)
  battle : bool;  (** A battle's action menu ({!Sv_readers.Battle_menu}). *)
  marker_shown : bool;  (** {!Sv_readers.Minimap_destination_marker.present}. *)
  t_ms : float;  (** The frame's daemon time. *)
}
(** One frame the walk watches. *)

type game_steps = {
  race : Wire.command list -> stop:(frame -> bool) -> frame option;
      (** The commands raced against [stop]: the frame it stopped on, [None]
          when they ran out. *)
  menu : Overworld_menu.game_steps;
      (** For the realign, the fork's [realign_player] with
          [REALIGN_OLD_MARKER]: Y, B back to the overworld, then L. *)
  meet_wild_battle : unit -> (bool, Engine_run.Failure.cause) result;
      (** A wild battle's menu on screen met as the walk's [wild] says, [true]
          when there was one. *)
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}
(** What the walk reads and does in the game. *)

val first_wait_ms : int
(** 2000: the fork's wait before the first hold, as a "Destination arrived"
    notice may show again for the marker before. *)

val hold_ms : int
(** 20000: one forward hold, the fork's realign period. *)

val holds : int
(** 2: the holds before the walk fails (the fork's 40 s). *)

val gone_ms : int
(** 1500: how long the marker stays unread on the overworld to be reached. *)

val off_overworld_ms : int
(** 60000: how long the walk waits for a battle or a dialog box once the
    overworld goes (the fork's 60 s). *)

val confirm_ms : int
(** 5000: how long the marker is looked for after a battle (the fork's
    [confirm_marker_present]). *)

val arrived : since:float option ref -> frame -> bool
(** Whether [frame] ends a run of frames on the overworld with no marker
    {!gone_ms} long; [since] keeps the run's start between calls. *)

val until_reached : game_steps -> (unit, Engine_run.Failure.cause) result
(** The walk: [Ok] once the marker is reached, or gone after a battle;
    [walk_failed] on a dialog box or after {!holds} holds with no arrival. *)

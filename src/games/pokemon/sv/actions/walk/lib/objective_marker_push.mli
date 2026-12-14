(** A walk's ends by an objective's minimap marker
    ({!Sv_readers.Minimap_objective_marker}): [objective_marker_shown],
    [objective_marker_near], and [titan_battle]'s check that the path ended at a
    Titan's battle menu. A Titan's marker is a fixed spot in the ground it
    roams, not the Titan, so the Titan is met by the walk's own legs.
    GamePilot's own: the fork rides laps of map markers until a dialog box shows
    (PokemonSV_AutoStory_Segment_18.cpp, checkpoint 39, section 4). *)

type game_steps = {
  marker : Gym_icon_push.game_steps;
      (** [read_icon] the objective marker's read; [push] with a still stick
          waits. *)
  read_battle_slot : unit -> int option;
      (** {!Sv_readers.Battle_menu.read} on a fresh frame. *)
  read_wild_battle : unit -> bool;
      (** {!Sv_readers.Wild_ball_button.shown} on a fresh frame. *)
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}
(** What the two ends read and do in the game. *)

val shown_wait_ms : int
(** How long {!until_shown} waits for the marker (40 s). *)

val until_shown : game_steps -> (unit, Engine_run.Failure.cause) result
(** [Ok] once the marker reads (or the overworld leaves: a wild battle, which
    the next walk ends); [objective_marker_not_shown] after {!shown_wait_ms}. *)

val near_px : float
(** How near the marker {!until_near} stops (15 px on the minimap). *)

val until_near : game_steps -> (unit, Engine_run.Failure.cause) result
(** Rides at the marker until within {!near_px} (or the overworld leaves);
    [objective_marker_not_near] with no marker at the start, none for 3 s, or
    after 60 s. *)

val at_battle : game_steps -> (unit, Engine_run.Failure.cause) result
(** [Ok] when a battle menu with no ball button (a Titan's, not a wild one's)
    shows within 20 s; else [battle_not_started]. *)

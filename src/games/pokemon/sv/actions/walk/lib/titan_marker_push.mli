(** A walk's ["end": "titan_marker_shown"] and ["end": "titan_marker"].

    The Titan's objective marker on the minimap
    ({!Sv_readers.Minimap_titan_marker}) is a fixed spot in the ground the Titan
    roams, not the Titan (Great Tusk, console A, 2026-12-12: a ride steered at
    it dithered on the spot with no Titan in view). So it only tells that the
    player is in that ground ({!until_shown}), and the Titan is met by the
    walk's own legs: their interrupt goes through the Titan's talk to its
    battle's menu and tells it from a wild battle's by the ball button
    ({!Sv_readers.Wild_ball_button}), and {!at_battle} checks the path ended
    there. GamePilot's own: the fork rides laps of map markers until a dialog
    box shows (PokemonSV_AutoStory_Segment_18.cpp, checkpoint 39, section 4). *)

type game_steps = {
  marker : Gym_icon_push.game_steps;
      (** [read_icon] the Titan marker's read; [push] with a still stick waits.
      *)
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
    the next walk ends); [titan_marker_not_shown] after {!shown_wait_ms}. *)

val near_px : float
(** How near the marker {!until_near} stops (15 px on the minimap). *)

val until_near : game_steps -> (unit, Engine_run.Failure.cause) result
(** A plan's ["end": "titan_marker_near"]: rides at the marker, the stick on
    its bearing read again after each 400 ms push, with no stop between. [Ok]
    within {!near_px} of it (or the overworld leaves, as {!until_shown});
    [titan_marker_not_near] with no marker at the start, none for 3 s, or after
    60 s. A read whose distance jumps 45 px from the last is another mark and
    is not taken. Within 75 px the hexagon turns yellow and reads no more:
    the rest is one hold on the last bearing, 46 ms a pixel. *)

val at_battle : game_steps -> (unit, Engine_run.Failure.cause) result
(** [Ok] when a battle menu with no ball button shows; else
    [battle_not_started]. *)

(** Running from a wild Pokémon that has noticed the player: the turn a walk
    holds once a "!" shows ({!Sv_readers.Alert_mark}). GamePilot's own, the rule
    a person follows crossing Area Zero's meadow by hand: the walk turns at once
    until the mark is well off the way ahead, and runs past one that is.

    Angles are degrees, positive to the right; a turn is from where the walk's
    stick points, as {!Pokemon_dodge}'s. *)

val bearing : Sv_readers.Alert_mark.mark -> float
(** Where a mark stands, right of the middle of the camera's view. *)

type t
(** What the walk is running from, and until when. *)

val calm : t
(** No Pokémon has noticed the player. *)

type sides = {
  room : float -> float;
      (** the room a turn keeps from the plane's hazards: not negative when it
          keeps 1 s off them ({!Pokemon_dodge.escape_room}) *)
  prefer : float;  (** the turn the walk would rather hold: toward its line *)
}
(** How a run's two sides are judged. *)

val noticed :
  ?sides:sides ->
  t ->
  t_ms:float ->
  stick:float * float ->
  held:float ->
  off_line:float ->
  Sv_readers.Alert_mark.mark list ->
  t
(** The state after a frame at [t_ms], the stick turned by [held]. The first
    mark counts (the reader's tallest), once two frames in a row show it. A mark
    dead ahead is left on the side the line is on ([off_line], right when
    positive). With [sides], the run goes past the mark's other side instead
    (capped, still 30 degrees off it) when that side keeps its room and the
    mark's own does not, or both do and it is nearer [prefer]; a run under way
    keeps its side while both do. *)

val turned : t -> t_ms:float -> deg:float -> t
(** The state holding the turn [deg] from now, as away from a mark: for a
    Pokémon known to come at the player, as the one a battle was fled from. *)

val turn : t -> t_ms:float -> held:float -> want:float -> float
(** The turn to hold: away from a mark less than 45 degrees off the way ahead
    (at most {!max_turn_deg}), else [want], but never nearer a mark at the side
    than [held] is. [want] again once the mark has been gone for {!hold_ms}. *)

val fleeing : t -> t_ms:float -> bool
(** Whether a mark is being turned from. *)

val max_turn_deg : float
(** 45: the most a run from a mark turns off where the stick points. *)

val hold_ms : float
(** How long a mark is run from after its last frame. *)

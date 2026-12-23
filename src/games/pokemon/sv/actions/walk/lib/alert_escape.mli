(** Running from a wild Pokémon that has noticed the player: the turn a walk
    holds once a "!" shows ({!Sv_readers.Alert_mark}). GamePilot's own, the rule
    a person follows crossing Area Zero's overworld by hand: the walk turns at
    once until the mark is well off the way ahead, and runs past one that is.

    Angles are degrees, positive to the right; a turn is from where the walk's
    stick points. *)

val bearing : Sv_readers.Alert_mark.mark -> float
(** Where a mark stands, right of the middle of the camera's view. *)

type t
(** What the walk is running from, and until when. *)

val calm : t
(** No Pokémon has noticed the player. *)

val noticed :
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
    positive). *)

val turned : t -> t_ms:float -> deg:float -> t
(** The state holding the turn [deg] from now, as away from a mark: for a
    Pokémon known to come at the player, as the one a battle was fled from. *)

val turn : t -> t_ms:float -> held:float -> want:float -> float
(** The turn to hold: away from a mark less than 24 degrees off the way ahead
    (capped at 45 degrees, and ignored when already ≥18 degrees off and
    diverging outward), else [want], but never nearer a mark at the side than
    [held] is. [want] again once the mark has been gone for {!hold_ms}. *)

val fleeing : t -> t_ms:float -> bool
(** Whether a mark is being turned from. *)

val hold_ms : float
(** How long a mark is run from after its last frame. *)

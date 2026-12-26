(** What a walk on timed sticks does when the pictures show it pressed against a
    rock or a wall ({!Visual_stall}), with no place needed: it runs back and
    aside for a moment, then on as before. Held up again soon, it tries the
    other side for longer, up to three times the first turn. It always runs, it
    only turns the left stick, and it has no say while something else steers.
    GamePilot's own. *)

type t
(** The turn under way, and the turns tried at this wall. *)

(** Who has the sticks on a frame. *)
type steering =
  | Own  (** The walk's own sticks, the left one pushed, in the overworld. *)
  | Elsewhere
      (** The dodge, a battle, a dialog, a scene or a stick at rest: standing
          still says nothing then, and a turn under way ends. *)

val start : t
(** No turn under way and none tried. *)

val look : t -> t_ms:float -> steering -> Visual_stall.verdict -> t
(** One frame's verdict. A stall counts only from when the present sticks were
    first pushed: a battle's still menu before them says nothing, and a turn has
    {!Visual_stall.stall_ms} to get the player loose. *)

val on_new_line : t -> turn:float -> t
(** The way run is kept when the walk's own stick changes under a turn: [turn]
    degrees more. *)

val turned_deg : t -> float
(** How far the left stick is turned now, in degrees clockwise; 0 when it is
    not. *)

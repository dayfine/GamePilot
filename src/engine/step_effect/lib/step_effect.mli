(** What a scripted list of moves does, as one value: where it leaves the
    player, which way it leaves them facing, each action with the place and the
    facing it happens at, and how long it all takes. Two scripts with the same
    effect do the same thing however their steps are written, so a test can show
    that a reshaped script (a plan's barrage as stops, a route as legs, a stick
    move split in two) still does what the old one did. Not in the fork:
    GamePilot's own, for tests.

    Distances are in walk-ms, the ground covered by holding the stick that many
    milliseconds at one nominal speed: a script's real speed is the same for
    both sides of a comparison, so it cancels out. Headings are compass degrees,
    clockwise from north. *)

(** One move of a script. *)
type move =
  | Face of float  (** Turn to a heading, in place, taking no time. *)
  | Walk of int  (** Walk forward, along the facing, for that many ms. *)
  | Walk_toward of float * int
      (** Walk toward a heading for that many ms, ending facing it: a stick leg.
      *)
  | Act of string  (** Do the named action in place, taking no time. *)
  | Wait of int  (** Stand still for that many ms. *)

type point = { east : float; north : float }
(** A place, from where the script starts, in walk-ms. *)

type act = { name : string; facing : float; at : point }
(** An action, with the facing and the place it happens at. *)

type t = {
  moved : point;  (** Where the script ends. *)
  facing : float;  (** The facing it ends with. *)
  acts : act list;  (** Its actions, in order. *)
  time_ms : int;  (** The time its walks and waits take. *)
}
(** A script's effect. *)

val of_moves : ?facing:float -> move list -> t
(** The effect of the moves, played from [facing] (default 0, north). *)

val equal : epsilon:float -> t -> t -> bool
(** Whether two effects are the same: places within [epsilon] walk-ms, headings
    within [epsilon] degrees (359.99 and 0 are close), the same actions in the
    same order and the same time. *)

val to_string : t -> string
(** The effect on a few lines, for a test's failure message. *)

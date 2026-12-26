(** How a leg over open ground is run toward a landmark when only its general
    direction is told ({!Sv_rules.Described_route}): no place is read. The
    player runs straight ahead all the time; what changes is the camera, a
    little at a time. It turns toward the landmark, or in the general direction
    as long as the landmark was not surely seen, and it tilts until the ground's
    far edge lies about the middle of the picture. This module decides; it reads
    and sends nothing. Headings are degrees in the route's own axes, right
    positive; times the daemon's, in ms. GamePilot's own, from
    [dev/sv/run_to_the_huts.py], which steered the last leg to Station 3 from
    outside the program. *)

type leg = {
  heading : float;  (** the general direction *)
  unseen_ms : float;
      (** how long the player may run with the landmark not seen, before the
          nearest thing at the side could be met *)
  longest_ms : float;  (** how long the whole leg may take *)
}
(** What is told of the leg. *)

type view = {
  edge_below : float option;
      (** the ground's far edge, degrees below the picture's middle; [None]
          where no ground shows *)
  landmark_right : float option;
      (** the landmark's middle, degrees right of the picture's; [None] when not
          found *)
}
(** What one picture shows. *)

type t
(** What is known while the leg is run. *)

val start : leg -> at_ms:float -> t
(** The leg begins now, its landmark not seen yet. *)

val look : t -> at_ms:float -> points:float -> view -> t
(** After the picture of this time, in which the camera points to the heading
    [points]. The landmark counts as seen when two finds in a row, at most 2 s
    apart, agree within 6 degrees; one more than 35 degrees off the general
    direction is something else. *)

val aim : t -> float
(** Where to run: where the landmark was last surely seen, or the general
    direction. *)

(** Why the walk cannot go on by this leg. *)
type lost =
  | Unseen of float  (** no landmark for so many ms *)
  | Too_long of float  (** so many ms on the leg, and it has not ended *)

val lost : t -> at_ms:float -> lost option
(** [None] while the leg may be run on. *)

type ahead = {
  points : float;  (** where the camera will point when the moves start *)
  tilted : float;
      (** what the sticks tilt it, down positive, between the picture and that
          time *)
  run_ms : float;  (** how long the moves are to last *)
}
(** The start of the next moves. *)

val next_moves : t -> view -> ahead -> Sv_rules.Walk_args.stick_move list
(** The moves from there: always running, with one small turn and tilt at most.
    A turn of under 3 degrees or a tilt of under 6 is not made; one laying turns
    12 degrees and tilts 8 at most, and the next goes on from there. *)

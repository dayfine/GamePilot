(** A long walk described as a person would: a few legs, each with its general
    direction, what to know about the ground and what ends it, and no places,
    times or sticks. A walk keeps to its corridor and keeps going, so a leg says
    neither. Headings are in degrees, right is positive, and 0 is the ahead of
    the ground's plane ({!Goal_route}). No walk steers or stops by them yet. *)

(** A side of the way, as the player runs. *)
type side = Left  (** To the left. *) | Right  (** To the right. *)

(** Where the ground of a leg leads. *)
type slope =
  | Down  (** The way on lies below: hidden until the camera looks down. *)
  | Up  (** The way on lies above. *)

(** What the ground looks like, as far as a leg tells grounds apart. *)
type ground =
  | Grass  (** Mostly green. *)
  | Bare  (** Rock, gravel or shallow water: anything but grass. *)

(** What ends a leg. *)
type until =
  | Until_ground of ground  (** The ground changes to this. *)
  | Until_heading of float  (** The player runs in this direction, roughly. *)
  | Until_landmark of string
      (** One of the walk's landmarks comes into view. *)
  | Until_sight of string  (** One of the walk's sights shows. *)

type leg = {
  name : string;  (** as a person would say it: "round the left bend" *)
  note : string option;  (** more for the reader of the file *)
  headings_deg : float list;  (** rough, in the order they are run *)
  keep : side option;  (** the side to take where there is a choice *)
  slope : slope option;  (** [None]: nothing to know about it *)
  drop : side list;  (** the sides where an edge lies close to the way *)
  confirm : string list;  (** landmarks seen on the right way, by name *)
  until : until;
}
(** One stretch of the walk. *)

type cue = {
  name : string;
  looks : string;  (** what a person sees *)
  read_by : string option;  (** what finds it; [None]: nothing does yet *)
}
(** Something to look for. *)

type t = {
  legs : leg list;  (** in order *)
  landmarks : cue list;  (** in the scenery: a tree, a station's huts *)
  sights : cue list;  (** on the screen: a text box *)
}
(** A walk's legs, and all that they may name. *)

val check : t -> (unit, string) result
(** [Error] when two legs, two landmarks or two sights share a name, when a leg
    names a landmark or sight that is not described, when nothing reads the one
    that ends it, or when no leg names a landmark. *)

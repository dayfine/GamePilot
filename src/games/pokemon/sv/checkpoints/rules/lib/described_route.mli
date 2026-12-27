(** A long walk described as a person would: a few legs, each with its rough
    headings, what it shows and what ends it, and no places, times or sticks.
    What the legs look for is described beside them. Headings are in degrees,
    right is positive, and 0 is the way the camera faces when the player first
    stands outside the walk's starting door, before any stick. No walk steers or
    stops by them yet. *)

(** How much of the ground ahead of the player is grass, in [0..1]; the boxes
    are the left, the middle and the right one. *)
type share =
  | At_least of float  (** The box straight ahead shows this share or more. *)
  | At_most of float  (** None of the boxes ahead shows more than this. *)

(** What is seen on a leg. Its end counts only after this was seen. *)
type shows =
  | Shows_grass of share  (** The ground the leg runs over. *)
  | Shows_landmark of string  (** A {!landmark} of the walk, by name. *)

(** What ends a leg. *)
type until =
  | Until_grass of share  (** The ground changes. *)
  | Until_heading of float  (** The player runs in this direction, roughly. *)
  | Until_sight of string  (** A {!sight} of the walk, by name. *)

type leg = {
  name : string;  (** as a person would say it: "round the left bend" *)
  note : string option;  (** more for the reader of the file *)
  headings_deg : float list;  (** rough, in the order they are run *)
  shows : shows;
  until : until;
}
(** One stretch of the walk. *)

type landmark = {
  name : string;
  looks : string;  (** what a person sees *)
  read_by : string option;  (** what finds it; [None]: nothing does yet *)
  on_legs : string list;
      (** the legs it is looked for on, by name: all that show it, maybe more *)
}
(** Something in the scenery that a leg heads for or passes. *)

type sight = {
  name : string;
  looks : string;  (** what a person sees *)
  read_by : string option;  (** what notices it; [None]: nothing does yet *)
}
(** Something the game shows once, such as a text box. *)

type t = {
  legs : leg list;  (** in order *)
  landmarks : landmark list;
  sights : sight list;
}
(** A walk's legs, and all that they may name. *)

val check : t -> (unit, string) result
(** [Error] when two legs, two landmarks or two sights share a name, when a leg
    names a landmark or sight that is not described or that nothing reads, or
    when a landmark's [on_legs] leaves out a leg that shows it or names one that
    is not there. *)

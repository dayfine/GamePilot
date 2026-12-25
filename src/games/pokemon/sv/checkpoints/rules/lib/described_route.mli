(** A long walk described as a person would: a few legs, each with its rough
    headings, what it shows and what ends it, and no places, times or sticks.
    What the legs look for is described apart ({!landmarks}). Headings are in
    degrees, right is positive, and 0 is the way the camera faces when the
    player first stands outside the section's starting door, before any stick.
*)

(** How much of the ground ahead of the player is grass, in [0..1]; the boxes
    are the left, the middle and the right one. *)
type share =
  | At_least of float  (** The box straight ahead shows this share or more. *)
  | At_most of float  (** None of the boxes ahead shows more than this. *)

(** What is seen on a leg. Its end counts only after this was seen. *)
type shows =
  | Shows_grass of share  (** The ground the leg runs over. *)
  | Shows_landmark of string  (** A {!landmark} of the section, by name. *)

(** What ends a leg. *)
type until =
  | Until_grass of share  (** The ground changes. *)
  | Until_heading of float  (** The player runs in this direction, roughly. *)
  | Until_sight of string  (** A {!sight} of the section, by name. *)

type leg = {
  name : string;  (** as a person would say it: "round the left bend" *)
  note : string option;  (** more for the reader of the file *)
  headings_deg : float list;  (** rough, in the order they are run *)
  shows : shows;
  until : until;
}
(** One stretch of the walk. *)

type route = { name : string; section : string; legs : leg list }
(** A section's walk, its legs in order; [section] is the name of its folder. *)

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

type landmarks = {
  section : string;
  landmarks : landmark list;
  sights : sight list;
}
(** All that a section's legs may name. *)

(** What is wrong, by the file to put right. *)
type mistake =
  | In_route of string  (** in the legs, or the two are of different sections *)
  | In_landmarks of string  (** in what the legs look for *)

val check : route -> landmarks -> (unit, mistake) result
(** [Error] when the two are of different sections, when two legs, two landmarks
    or two sights share a name, when a leg names a landmark or sight that is not
    described or that nothing reads, or when a landmark's [on_legs] leaves out a
    leg that shows it or names one the route does not have. *)

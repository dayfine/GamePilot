(** How late the loop from a picture to the sticks is on one setup: a console,
    its capture card and its daemon. An input of a walk: how long one waits
    follows from it ({!Loop_limits}). Another setup, a replay and a scripted
    daemon each differ in these. GamePilot's own. *)

type t = {
  picture_lag_ms : float;
      (** from the sticks to the picture that shows what they did: a picture is
          of the sticks of so much earlier *)
  swap_ms : int;
      (** from the frame that asks for other sticks to their start, in which the
          old ones run on *)
  map_read_every_ms : float;
      (** from one picture searched for its place on the maps to the next, at
          the least: searched more often, they hold the sticks up *)
}
(** Each in the daemon's ms. *)

val on_console : t
(** The Switch and its capture card. A swap takes between 100 and 250 ms there;
    this one is in between. *)

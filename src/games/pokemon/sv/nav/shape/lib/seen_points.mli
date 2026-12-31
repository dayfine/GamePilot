(** Points of a scene placed in space, by how they shifted between two pictures
    taken as the player ran. A length of 1 is about a second of running: a run
    is taken to cover 0.97 a second. GamePilot's own. *)

type shift = {
  dx : float;
  dy : float;  (** to where the older picture showed the same *)
  miss : float;  (** how far the way back ends from where it began *)
}
(** How a pixel shifted, in pixels. *)

type shifts = {
  taken_ms : float;  (** when the newer picture was taken *)
  since_ms : float;  (** from the older one to it; above 0 *)
  step : int;  (** pixels between two that were followed *)
  cols : int;
  shifts : shift array;  (** row by row from the top left *)
}
(** Of the whole picture. *)

type t = {
  t_ms : float;  (** when the newer picture was taken *)
  dt_ms : float;  (** from the older one to it *)
  move : Camera_move.t;
  share : float;  (** of the points that agree with that move *)
  ran : float * float;
      (** how far the player went, to the right of the newer view and along it
      *)
  points : (Space.vector * bool) list;
      (** from the newer picture's camera; true for the lower part of the
          picture, where the player's feet are *)
}
(** What two pictures show. *)

val read : shifts -> t option
(** [None] when too few are certain. The player, the minimap and a talk's words
    are left out. *)

val ran_under : t -> height:float -> (float * float) option
(** How far the player really went, as in [ran] but not by the pace of a run: by
    how high over the ground the camera is known to stand. [None] when few of
    the points are in the lower part of the picture, where the ground is. *)

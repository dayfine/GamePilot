(** How a camera that follows a running player moved between two pictures, by
    where the same points stand in both. GamePilot's own. *)

type t = {
  turn : float;  (** how far right of the older view the newer one looks *)
  tilted : float;
      (** how far the older view looks down, less how far the newer does:
          positive when the view came up *)
  way : float;  (** which way the camera went, right of the newer view *)
  dip : float;  (** how far below that way the newer view looks *)
  roll : float;  (** how far clockwise the camera leaned over since *)
}
(** From the older picture to the newer one, in radians. *)

type seen = {
  now : Space.vector;  (** towards the point in the newer picture *)
  before : Space.vector;  (** and in the older one *)
}
(** One point; both reach one focal length deep. *)

type fit = {
  move : t;
  share : float;  (** of the points that agree with it, 0 to 1 *)
}
(** What the points say. *)

val find : focal:float -> turn:float -> seen array -> fit option
(** The likeliest move, [focal] in pixels, [turn] a first guess of it; [None]
    without points. *)

val turned : t -> Space.rotation
(** From the newer picture's axes to the older one's. *)

val toward : t -> Space.vector
(** The way it went, of length 1, along the older picture's axes. *)

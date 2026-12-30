(** Directions and turns in space, along the camera's axes: right, down, deep.
    GamePilot's own. *)

type vector = { x : float; y : float; z : float }
(** Right, down and deep. *)

type rotation
(** A turn about the camera. *)

val about_right : float -> rotation
(** By this many radians about the axis to the right: what looked ahead looks
    further up. *)

val about_down : float -> rotation
(** About the axis down: what looked ahead looks further right. *)

val about_deep : float -> rotation
(** About the axis into the picture: clockwise as one looks along it. *)

val after : rotation -> rotation -> rotation
(** [after r first]: [first], then [r]. *)

val apply : rotation -> vector -> vector
(** The vector turned. *)

val columns : rotation -> vector * vector * vector
(** Where it turns the axes to: right, down, deep. *)

val dot : vector -> vector -> float
(** Their scalar product. *)

val cross : vector -> vector -> vector
(** Their vector product: square to both. *)

val degrees : float -> float
(** Of so many radians. *)

val radians : float -> float
(** Of so many degrees. *)

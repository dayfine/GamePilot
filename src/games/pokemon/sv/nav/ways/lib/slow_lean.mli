(** Eases a run off the way its leg leads, toward a way read less surely, such
    as one beside a wall ({!Wall_beside}). GamePilot's own. *)

type t
(** How far off the leg's lead to run. *)

val none : t
(** Before the first picture of a leg. *)

val look : t -> at_ms:float -> lead:float -> wanted:float -> t
(** After a picture taken at [at_ms], by which the leg leads to [lead] and the
    other way is [wanted]. It nears three quarters of the turn between them,
    most of the way in 4 seconds of pictures. *)

val heading : t -> lead:float -> float
(** Where to run on a leg that leads to [lead]. *)

(** The next stretch of a walk's way while the last still runs: its source asked
    at every picture, and the way it gives kept until it is due. GamePilot's
    own. *)

type t
(** A walk's source, and the way that waits for its start. *)

(** What the walk is to do after an event. *)
type due =
  | Run_on  (** what runs goes on; after a flee, what ran before it *)
  | Take of Way_source.run  (** it goes out now *)
  | Lost of string  (** the source gives up, for this *)
  | At_the_end  (** the source's way is run to its end *)

val make : Way_source.t -> t
(** Nothing waits yet. *)

type heard = {
  due : due;
  estimate : Sv_place.Walk_estimate.t;  (** as the source leaves it *)
  next : t;  (** from now on *)
}
(** What an event comes to. *)

val on : t -> Sv_place.Walk_estimate.t -> Way_source.event -> heard
(** Tells the source and its camera. At a picture a way is due from its start
    on, but not while the camera is pushed; one that is too late or too old, or
    begins elsewhere, is dropped. After a flee only a way told then is due, at
    once; that the source gives up or is at its end is not heeded. *)

val ground : t -> Sv_avoid.Rock_room.points
(** {!Way_source.t}'s [ground]. *)

val companions : t -> bool
(** {!Way_source.t}'s [companions]. *)

val downhill : t -> bool
(** {!Way_source.t}'s. *)

val beside : t -> Sv_rules.Route_legs.beside
(** {!Way_source.t}'s. *)

val course : t -> Sv_place.Walk_estimate.t -> t_ms:float -> float option
(** {!Way_source.t}'s. *)

val camera :
  t ->
  Sv_place.Walk_estimate.t ->
  t_ms:float ->
  start_ms:float ->
  Sv_ways.Path_sticks.camera_wish * t
(** What the source wishes of the camera in a stretch that starts then. *)

val camera_meanwhile :
  t ->
  Sv_place.Walk_estimate.t ->
  t_ms:float ->
  start_ms:float ->
  Sv_ways.Path_sticks.camera_wish * t
(** The same for what is left of the stretch that runs, sent anew from then on:
    [As_it_is] while a way waits or the camera is pushed. *)

(** Why a way was dropped; the figures are ms. *)
type dropped =
  | Before_the_flee  (** its picture is from before the last battle was over *)
  | Too_old of float  (** the age of its picture *)
  | Too_late of float  (** after its start *)
  | From_elsewhere
      (** the walk is not reckoned to be where its path begins
          ({!Way_start.holds}) *)

(** What is worth a line in the log. Not told: a way that a later one replaced,
    and one from before a flee that waited then or came with it. *)
type news =
  | Taken of { at_ms : float; worked_out : Way_source.worked_out }
      (** given to the walk to run, at the event of this time *)
  | Dropped of dropped  (** a way that was never run *)
  | Not_known of string  (** the source's reason, once while it stays so *)

val news : t -> news list * t
(** What was not taken from it before, in order. *)

val text : news -> string
(** For the log. *)

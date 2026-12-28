(** Where pictures show the player, read in point maps ({!Sv_place.Place_maps}):
    the one owner of the probe, of which maps it looks in, and of what it read.
    It judges no place: a walk along places ({!Sv_dodging.Place_way}) or the log
    ({!Live_place_log}) does. A batch of sticks keeps its maps, so one that runs
    further than they reach reads nothing at its end. GamePilot's own. *)

type t
(** A checkpoint's reader, its probe held. *)

val holding :
  delays:Sv_motion.Loop_delays.t ->
  picture:Wire.box ->
  log:(string -> unit) ->
  Point_map_files.t option ->
  (t option -> 'a) ->
  'a
(** Uploads the maps and holds one probe, ["place"], while the function runs, as
    often as the delays let it be read. With no maps nothing is sent. Maps the
    probe cannot take are logged, and the function runs without. *)

(** {1 What was read} *)

type reading = {
  maps : Sv_place.Place_maps.map list;  (** those it was read in *)
  seen : Wire.Camera_place.t;
  read_ms : float;  (** the time of the first frame that had it *)
  place : (Sv_motion.Goal_walk.pose, Sv_place.Place_check.unread) result;
  covered : bool;  (** the maps show the ground where the player was due *)
}
(** One picture. *)

val newest : t -> Effects.measurements -> reading option
(** The last picture read, this frame's included. *)

val newest_place :
  t -> Effects.measurements -> Sv_place.Place_belief.picture option
(** The last one that shows the player. *)

val look_in_battle :
  t -> Sv_place.Walk_estimate.t -> Sv_motion.Goal_walk.pose option
(** Where a battle's camera shows the player, in the maps near where the
    estimate has them and those behind. It waits a second and a half at most,
    and logs what it read. [None] at once unless the last batch ended at a
    battle's menu, where the game waits. *)

(** {1 Which maps to look in} *)

type count = {
  at : t_ms:float -> Sv_motion.Goal_walk.pose;
  course : t_ms:float -> float option;
      (** the heading the walk runs in, when it is not the camera's *)
}
(** Where a walk's sticks have the player. *)

val choose_maps : t -> count -> unit
(** Gives the probe the maps to look in from here on, when they are others than
    it has: {!Sv_place.Place_maps.after_misses} of where the player should be
    now and of the batches in a row whose pictures told no place. Only between
    two batches: it is an effect. *)

val leading : t -> Sv_place.Walk_estimate.t ref -> (unit -> 'a) -> 'a
(** While the function runs, a walk goes by the places read: {!listener} chooses
    the maps by this estimate, the walk's own, and tells it the camera's tilt as
    each picture has it. *)

val leads : t -> Sv_dodging.Frame_listener.walk -> bool
(** Whether this is that walk. *)

val listener : t -> Sv_dodging.Frame_listener.t
(** Goes before all that use what is read. *)

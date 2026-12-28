(** The log line of a picture read in point maps: what became of its place on
    the walk, and what each map found. GamePilot's own. *)

(** What became of it; [due] is where the sticks had the player. *)
type told =
  | Believed of {
      place : Sv_motion.Goal_walk.pose;
      due : Sv_motion.Goal_walk.pose;
    }  (** the walk goes on from it *)
  | Unexpected of {
      place : Sv_motion.Goal_walk.pose;
      due : Sv_motion.Goal_walk.pose;
    }  (** doubted, until more places bear it out *)
  | Passed_over of Sv_motion.Goal_walk.pose
      (** The walk never judged it: a newer one came first, it was taken in a
          battle or too soon after one, or the walk ended. *)
  | Unread of Place_check.unread  (** the maps give no place *)

val line : maps:Place_maps.map list -> Wire.Camera_place.t -> told -> string
(** The maps are those the picture was read in, in their order. *)

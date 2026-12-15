(** Reader: an egg waits at the Four Island Day Care. Ported from the fork's
    [DaycareManDetector] (Inference/PokemonFRLG_DaycareManDetector.cpp), which
    [EggRng] watches after leaving the Day Care house. Pose: below its door at
    (12, 14), the exit walk done. With an egg pending, FourIsland's OnTransition
    moves the man from (16, 13) onto the grass at (16, 14), four tiles right of
    the player; four anchors (grass, pond, sand, the Center's roof) rule out
    fades and other maps. Boxes, colors and limits are the fork's. *)

val probes : Wire.probe_spec list
(** The man's box and the four anchors, color stats every frame. *)

(** {1 Thresholds} *)

val max_distance : float
(** How far a box's channel shares may lie from its color's (the fork's 0.25).
*)

val max_stddev_sum : float
(** How flat a box must be (the fork's 20). *)

(** {1 Probe ids} *)

val man_id : string
(** The grass at (16, 14), where the man stands when an egg waits. *)

val anchor_ids : string list
(** The scene's four anchors. *)

(** {1 Reader} *)

val scene : Effects.measurements -> bool
(** The four anchors hold: the frame shows the pose's scene. *)

val egg_waiting : Effects.measurements -> bool
(** The scene holds and the man's grass box is not plain grass: the man stands
    on (16, 14), an egg waits. The fork's [detect]. *)

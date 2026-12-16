(** The key-frame probe ([core.keyframe_match@1]) on the simulated meadow: each
    reference picture is a camera pose on the plane looking at a scene some
    seconds ahead, and a frame's fit against it is worked out from where the
    player stands and where the camera points, as the daemon would report it
    (inliers, the frame centre's shift in the picture, the scale). Readings come
    one per {!every_ms} and reach the walk {!delay_ms} after their frame, as on
    the console (run 99.56-1: 0.8 to 1.2 s). The walk turns them into its own
    hits ({!Sv_walk.Keyframe_watch.hits_of}) as it does the daemon's. *)

type picture = {
  image : string;  (** the picture's file under the SV landmark assets *)
  at : Meadow_world.vec;  (** where it was taken *)
  heading : float;  (** the camera's heading then *)
  scene : float;
      (** how far ahead the features that fix its heading stand, s: the frame's
          yaw against it has their parallax *)
  depth : float;
      (** how far ahead the features that fix its scale stand, s: a frame taken
          [d] s behind it along its heading reads a scale of
          [(depth + d) / depth] *)
  range : float;  (** a frame farther than this from [at] does not fit *)
}
(** A reference picture's pose. *)

val focal_px : float
(** The game camera's focal length at 640 px wide: 367 px. *)

val width_px : float
(** The probe's work width: 640 px. *)

val half_view_deg : float
(** Half the camera's horizontal view: [atan (320 / 367)], 41 degrees. *)

val peak_inliers : float
(** The inliers of a frame taken where and as the picture was. *)

val fit : Meadow_world.t -> picture -> Wire.Keyframe_match.hit
(** The frame's fit now: [dx] the share of the width the frame's centre lands
    right of the picture's ([focal * tan] of the scene's bearing left of the
    camera), [scale] from how far behind the picture the player stands; none
    (all zero) beyond [range] or with the scene out of view. *)

val delay_ms : float
(** 800: a reading reaches the walk this long after its frame. *)

val every_ms : float
(** 250: the probe's [min_dt_ms] of 200 and the matching. *)

type probe
(** A probe over some pictures, its readings on their way. *)

val probe : picture list -> probe
(** A fresh probe: no reading until a frame's has come through. *)

val pictures : probe -> picture list
(** The probe's pictures, in order. *)

val fresh : probe -> probe
(** The same pictures, no reading on its way: after a battle. *)

val for_gate : picture list -> Sv_rules.Keyframe_gate.t -> probe
(** A fresh probe over a gate's references, each {!find}'s picture. *)

val reading : probe -> Meadow_world.t -> Sv_rules.Keyframe_gate.hit list option
(** The latest reading come through by now, one hit per picture in order, as the
    walk reads the daemon's result; [None] before the first. *)

val unseen : string -> picture
(** A picture the scene does not place: it never fits. *)

val find : picture list -> string -> picture
(** The picture of that image, {!unseen} when there is none. *)

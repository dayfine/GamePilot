(** The [core.keyframe_match@1] probe for a {!Sv_rules.Keyframe_gate}: its
    references uploaded from the SV landmark assets, and each frame's fits read
    back. The probe's settings are those the rock spot's gate was tuned with:
    pictures at 640 x 360, 1500 SIFT features, ratio 0.75, RANSAC at 6 px,
    features from the top 250 rows less the player and the minimap, one reading
    per 200 ms. GamePilot's own. *)

type watch = {
  probes : Wire.probe_spec list;
  read : Effects.measurements -> Sv_rules.Keyframe_gate.hit list option;
      (** the latest fits, one per reference; [None] before the first *)
}
(** The probe to hold while the gate is read, and its reader. *)

val probe_id : string
(** The probe's id, ["keyframe"]. *)

val probe : string list -> (Wire.probe_spec, string) result
(** The probe over these uploaded reference hashes. *)

val hits_of : Wire.probe_result -> Sv_rules.Keyframe_gate.hit list option
(** A [core.keyframe_match@1] result's fits; [None] for another kind. *)

val watch : Sv_rules.Keyframe_gate.t -> (watch, string) result
(** Uploads the gate's references and builds its probe; [Error] when a reference
    does not load. *)

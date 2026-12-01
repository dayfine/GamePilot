(** The bridge below Route 12's (14, 69), where the player faces the sleeping
    Snorlax. From console B's 08-wake-snorlax run (2026-11-29). *)

val probes : Wire.probe_spec list
(** Color counts on the bridge and its surroundings, and the dialog probes. *)

(** Whether the captured frame confirms the bridge is clear. *)
type verdict =
  | Clear
      (** The planks on Snorlax's tile are exposed and there is no dialog. *)
  | Unconfirmed  (** The probes reported without showing a clear bridge. *)
  | Unread  (** Some of the required probes did not report. *)

val classify : Effects.measurements -> verdict
(** Classifies a frame with the player stopped on (14, 69), facing south. *)

val read : unit -> verdict
(** Subscribes to the probes and classifies the first measured frame. *)

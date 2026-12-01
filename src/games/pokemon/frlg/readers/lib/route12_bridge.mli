(** The bridge below Route 12's (14, 69), where the player faces the sleeping
    Snorlax. From console B's 08-wake-snorlax run (2026-11-29). *)

val probes : Wire.probe_spec list
(** Color counts on the bridge and its surroundings, and the dialog probes. *)

val clear : Effects.measurements -> bool
(** The planks on Snorlax's tile are exposed and the overworld has no dialog.
    Use with the player stopped on (14, 69), facing south. *)

val read : unit -> bool option
(** Reads {!clear} from one measured frame. [None] when the probes did not
    report in time. *)

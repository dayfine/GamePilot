(** Execution state of a running, stopped, failed, or finished sequence, and its
    resume point calculation. Pure: JSON serialization only, no filesystem I/O.
*)

(** Status of one expanded step. *)
type step_status =
  | Pending  (** Not started yet. *)
  | Running  (** Currently executing (counts as failed if the process died). *)
  | Passed  (** Completed successfully. *)
  | Failed of string  (** Failed with this reason. *)
  | Skipped  (** Skipped because an earlier step failed or stopped. *)
  | Stopped  (** Stopped by user/hub stop request. *)
  | Done_by_hand  (** Marked complete by [--resume SEQ_ID --after STEP]. *)

type step_record = {
  index : int;  (** 1-based step index. *)
  iteration : int;  (** 1-based iteration number. *)
  program : string;  (** Registered program ID. *)
  series_id : string;  (** Unique series ID ([<seq_id>-<step>]). *)
  status : step_status;  (** Current status of this step. *)
}
(** Recorded state of one step in [sequence.json]. *)

type t = {
  seq_id : string;  (** Unique run ID of this sequence execution. *)
  sequence_id : string;  (** Sequence definition ID (from the file). *)
  title : string;  (** Human-readable title. *)
  steps : step_record list;  (** All steps in order. *)
  abandoned : bool;  (** Marked abandoned by [gamepilot sequence abandon]. *)
}
(** Full state of a sequence execution. *)

val series_id : seq_id:string -> step_index:int -> string
(** Deterministic non-colliding series ID: ["<seq_id>-<step_index>"]. *)

val init : seq_id:string -> Sequence_expand.expanded -> t
(** Creates an initial state with every step [Pending]. *)

val mark_step : t -> index:int -> step_status -> t
(** Updates the status of the step with 1-based [index]. *)

val mark_done_by_hand : t -> step:int -> (t, string) result
(** Marks step [step] as [Done_by_hand] for [--resume --after STEP]; errors if
    [step] is out of range. *)

val abandon : t -> t
(** Marks the sequence abandoned. *)

val resume_point : t -> int option
(** 1-based index of the first step that is neither [Passed] nor [Done_by_hand];
    [None] when every step is done or the sequence is abandoned. *)

val to_json : t -> Yojson.Safe.t
(** Serializes the sequence state to JSON. *)

val of_json : Yojson.Safe.t -> (t, string) result
(** Deserializes a sequence state from JSON. *)

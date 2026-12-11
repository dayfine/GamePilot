(** JSON format ([gamepilot-sequence/1]) for multi-program sequence files
    ([*.sequence.json]). Pure: decodes, validates structure, and serializes. *)

(** What the runner does when a step fails. *)
type on_failure =
  | Stop
      (** End the sequence failed and leave the console as the step left it. *)
  | Next_iteration
      (** Run the failed iteration's [always] steps, then move to the next. *)

type option_decl = {
  key : string;  (** CLI [--options] key, e.g. ["languages"]. *)
  selects : string;  (** [for_each] variable filtered by this option. *)
  doc : string;  (** One-line description of what the option selects. *)
}
(** One sequence-level option declared in the file. *)

type step_spec = {
  program : string;  (** Registered program ID, e.g. ["plza.autostory"]. *)
  options : (string * string) list;
      (** Option templates; [{var}] placeholders are substituted per iteration.
      *)
  always : bool;
      (** Clean-up step that still runs under [Next_iteration] on failure. *)
}
(** One step template in a sequence. *)

type t = {
  id : string;  (** Sequence slug, e.g. ["plza-language-sweep"]. *)
  title : string;  (** Short human-readable title. *)
  options : option_decl list;  (** Sequence-level options. *)
  for_each : (string * string) list list;
      (** Iteration variable sets; empty means run [steps] once. *)
  steps : step_spec list;  (** Ordered steps run per iteration. *)
  on_failure : on_failure;  (** Failure policy (default [Stop]). *)
}
(** A decoded sequence file. *)

val format : string
(** ["gamepilot-sequence/1"]. *)

val on_failure_to_string : on_failure -> string
(** ["stop"] or ["next_iteration"]. *)

val of_json : Yojson.Safe.t -> (t, string) result
(** Decodes and structurally checks a sequence JSON value. *)

val to_json : t -> Yojson.Safe.t
(** Encodes a sequence back to [gamepilot-sequence/1] JSON. *)

val load : string -> (t, string) result
(** Reads and decodes a [*.sequence.json] file from disk. *)

(** JSON format ([gamepilot-queue/1]) for queue files ([*.queue.json],
    docs/design/Queue-Runner.md): single checkpoints, each with an attempt
    budget, in round-robin groups, with steps run after a pass. Pure. *)

(** Where a step's plans are. *)
type target =
  | Program of string  (** A registered program id. *)
  | Plan_dir of string  (** A plan folder's path. *)

type step = {
  target : target;  (** Its plans. *)
  checkpoint : string;  (** The checkpoint run ([--from C --to C]). *)
  options : (string * string) list;
      (** The queue's options, then the step's own over them. *)
}
(** One checkpoint run. *)

type entry = {
  id : string;  (** Unique in the queue (default: the checkpoint). *)
  title : string option;  (** What a person reads for it (default: the id). *)
  step : step;  (** What each attempt runs. *)
  attempts : int;  (** Runs per round (at least 1). *)
  on_pass : step list;  (** Run once, in order, after a pass. *)
}
(** One target with its budget. *)

type group = {
  rounds : int;  (** Rounds (at least 1). *)
  entries : entry list;  (** Round-robined in order. *)
}
(** A round-robin group; a lone entry is a group of one round. *)

type t = {
  id : string;  (** Queue slug. *)
  title : string;  (** Short title. *)
  miss_reasons : string list;
      (** A failed run whose ending contains one of these is a miss. *)
  groups : group list;  (** Run in order. *)
}
(** A decoded queue file. *)

val format : string
(** ["gamepilot-queue/1"]. *)

val entries : t -> entry list
(** Every entry, in file order. *)

val target_name : target -> string
(** The program id or the plan folder. *)

val of_json : Yojson.Safe.t -> (t, string) result
(** Decodes and checks a queue (unique ids, positive budgets). *)

val load : string -> (t, string) result
(** Reads and decodes a queue file. *)

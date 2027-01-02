(** One [frlg.link_trade] command line, and what it asks for once checked:
    everything a run can refuse is refused before a console is held. *)

type t = {
  daemon : string;  (** The daemon binary. *)
  runs_dir : string;  (** Where the run folder goes. *)
  console_ids : string list;  (** [--consoles], in role order (left, right). *)
  options : (string * string) list;  (** [--options], every console's. *)
  slot_options : (string * (string * string) list) list;
      (** [--slot-options], by slot name or index. *)
  program : (string * string) list;
      (** The registry's run fields, for run.json ({!Run_record.info}). *)
  keep_session : bool;
      (** [--keep-session]: attach to each console's running watch session
          without restarting a stale daemon. *)
  log : string -> unit;
}
(** One run's command line: the daemon, where its folder goes, the consoles and
    the options. *)

val make :
  ?slot_options:(string * (string * string) list) list ->
  ?program:(string * string) list ->
  ?keep_session:bool ->
  ?log:(string -> unit) ->
  daemon:string ->
  runs_dir:string ->
  console_ids:string list ->
  options:(string * string) list ->
  unit ->
  t
(** No slot options, no run fields and no log unless given. *)

val saves_at_desk : t -> bool
(** Whether each game is saved at the Direct Corner ([save_at_desk=true]). *)

type asked = {
  plan : Trade_plan.t option;  (** The trades; [None] with [stop_at=desk]. *)
  starts : (string * Grid_geometry.Direction.t) list;
      (** Each role's facing outside its Center door; empty with [start=desk].
      *)
}
(** What a checked command line asks the run to do. *)

val check : t -> (asked, string) result
(** [Error] on an option or value the program does not declare, a slot option of
    no slot or other than [town], a schedule the planner refuses, or (with
    [start=door]) a console with no town or one the places table lacks. *)

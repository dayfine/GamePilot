(** [gamepilot run frlg.link_trade --consoles LEFT,RIGHT]: both consoles held
    together ({!Live_run.Multi_hold}), one daemon and watch page each in one run
    folder ({!Live_run.Multi_console_run}), then the phases in turn, all
    consoles at once: [up] (each console's first frame), [desk] (with
    [start=door], each walks from outside its town's Center door to the 2F
    Direct Corner, {!Desk_walk}) and, unless [stop_at=desk], the trades
    ({!Live_link_trade.run_on_consoles}). A failure on one console stops the
    other ([Fail_fast]). *)

type setup = {
  daemon : string;  (** The daemon binary. *)
  runs_dir : string;  (** Where the run folder goes. *)
  console_ids : string list;  (** [--consoles], in role order (left, right). *)
  options : (string * string) list;  (** [--options], every console's. *)
  slot_options : (string * (string * string) list) list;
      (** [--slot-options], by slot name or index. *)
  log : string -> unit;
}
(** One run's command line: the daemon, where its folder goes, the consoles and
    the options. *)

val slot_options_of : setup -> int -> string -> (string * string) list
(** The options of the [i]th slot, named [slot]: every console's, then its own
    (by name or index), the later winning. *)

val run : setup -> (unit, string) result
(** The whole run. [Error] when a console is unknown or held, a daemon does not
    start, or a phase fails on any console. *)

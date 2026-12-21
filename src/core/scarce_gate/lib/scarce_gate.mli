(** Whether a run must ask the scarce-run gate before it starts, and for which
    console (.agents/rules/scarce-runs.md, "Any agent CLI: the check is at the
    resource"). A program run on a Switch console is the scarce run: an agent
    starts it through the gate (dev/scarce/console_run.sh), which gives the run
    [SCARCE_RUN_ID]; the runner then asks
    [sh dev/lib/scarce-run.sh verify --resource R] before it touches the
    console. A person's run is not asked. Pure: the caller reads consoles.json,
    the terminal and the environment, and asks the script.

    Which flags make a run on a console, and the resource's name, are those of
    dev/scarce/console_run.sh and of the hook's patterns in dev/scarce-run.conf:
    [--console ID] that is not the emulator, [--consoles], [--serial],
    [--capture], or [--backend switch] without [--replay]. It also sees the one
    run the hook cannot: no backend flag on a machine whose consoles.json lists
    one console, a Switch (Console_config.expand_console_flag gives the run that
    console). *)

(** Whether a run asks the gate. *)
type decision =
  | Not_a_console_run
      (** The emulator, or a [--replay] dry run: never asked. *)
  | Human
      (** A person's run: [SCARCE_RUN_HUMAN=1], or a terminal on stdin (an
          agent's shell has none). *)
  | Ask of string
      (** An agent's run on a console: ask the gate's [verify] for this
          resource, the console's id in consoles.json (["console-a"]). *)

type context = {
  consoles : Console_config.t;
      (** consoles.json's consoles; [[]] when it is missing or unreadable. *)
  stdin_is_terminal : bool;  (** [Unix.isatty Unix.stdin]. *)
  getenv : string -> string option;  (** The environment, [Sys.getenv_opt]. *)
}
(** What the decision reads of the machine. *)

val human_env : string
(** ["SCARCE_RUN_HUMAN"]: set to ["1"] it marks a person's run. A run decided
    {!Human} by its terminal sets it, so the runs it starts (--detach) are a
    person's too; the hub sets it for the runs it starts. *)

val decide :
  ?implicit_console:bool -> context -> string list -> (decision, string) result
(** The decision for a run's flags as given, before Console_config's expansion.
    [implicit_console] (default true) says the runner gives a run with no
    backend flag the only configured console; a single plan (--plan) attaches to
    a running daemon and does not. [Error] for an agent's run on a console whose
    console cannot be told (devices no console has, or [--backend switch] with
    several Switch consoles listed, or [--consoles] naming several), saying to
    name it with [--console ID], as console_run.sh refuses it. *)

(** Shared CLI flag parsing and console/owner resolution for [gamepilot]
    subcommands: [--console], [--owner], [--runs-dir] and [--daemon]. *)

type t = {
  console : string option;  (** Console ID from [--console ID]. *)
  owner : string option;  (** Explicit owner from [--owner NAME]. *)
  runs_dir : string option;  (** Runs directory from [--runs-dir DIR]. *)
  daemon : string option;  (** Daemon binary path from [--daemon PATH]. *)
}
(** Common console, owner, runs-dir and daemon flag values. *)

val empty : t
(** Empty flag values with every field unset. *)

val step :
  ?console:bool ->
  ?owner:bool ->
  ?runs_dir:bool ->
  ?daemon:bool ->
  t ->
  string list ->
  (t * string list) option
(** [step ?console ?owner ?runs_dir ?daemon t args] consumes one enabled common
    flag from the head of [args], returning the updated {!t} and remaining
    arguments, or [None] when the head is not an enabled flag. *)

val unknown_arg : ?cmd:string -> string list -> ('a, string) result
(** [unknown_arg ?cmd args] formats an unknown-argument error for the head of
    [args], prefixed with [cmd ^ ": "] when [cmd] is given. *)

val parse_nonneg : flag:string -> string -> (int, string) result
(** [parse_nonneg ~flag value] parses a non-negative integer for [flag],
    returning ["bad <flag> <value>"] on invalid input. *)

val claim_root : unit -> string
(** Default root directory for console claim files. *)

val resolve_owner : t -> string
(** Resolves the caller's owner label from [t.owner] or the current user. *)

val require_console_owner : cmd:string -> t -> (string * string, string) result
(** Resolves a required [--console ID] to its claim key and resolves the owner,
    failing with ["<cmd>: --console ID is required"] when unset. *)

val console_key : string -> (string, string) result
(** The claim key of the console a person named ({!Console_config.lookup}: ["b"]
    for ["console-b"]), or of the name as typed when none is configured. *)

val resolve_console_key_opt : t -> (string option, string) result
(** Resolves an optional [--console ID] to its claim key, or [Ok None] when
    unset. *)

val daemon_or_default : t -> string
(** Daemon path from [--daemon PATH], or the default daemon path. *)

val runs_dir_or_default : t -> string
(** Runs directory from [--runs-dir DIR], or the default runs directory. *)

val apply_session : t -> Console_session.options -> Console_session.options
(** Applies any [--daemon] and [--runs-dir] overrides in [t] onto [session]. *)

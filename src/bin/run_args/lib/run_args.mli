(** What [gamepilot run] runs, from its args, and the old
    [gamepilot checkpoints] and [gamepilot checkpoint] forms it replaces, which
    still work: each says its [gamepilot run] form on stderr, then runs it. The
    target is a program id ([PROGRAM] or [--program]), a plan folder (a path
    with a [/], or [--plan-dir]) or one plan file ([--plan]); a bare name is
    always a program id. Pure: it reads no files. *)

type target =
  | Program of string  (** A program registry id. *)
  | Plan_folder of string  (** A checkpoint plan folder. *)
  | Plan of string  (** One checkpoint plan file. *)
  | Sequence of string  (** A [*.sequence.json] file. *)
  | Resume_sequence of string  (** Resume an existing sequence by its run ID. *)

type t = { target : target; flags : string list }
(** The target and the flags left for its runner, in their order. *)

val parse : string list -> (t, string) result
(** [gamepilot run]'s args: one of [--plan FILE], [--program ID] and
    [--plan-dir DIR] anywhere, else the first arg: a plan folder when it is a
    path (it has a [/], or a backslash on Windows) and a program id otherwise.
*)

(** Result of translating a deprecated command into [gamepilot run] args. *)
type old_command =
  | Not_old_command
      (** The command name is neither [checkpoints] nor [checkpoint]. *)
  | Invalid_old_args of string
      (** Recognized old command, but invalid arguments. *)
  | Run of t  (** Translated [gamepilot run] arguments. *)

val of_old_command : string -> string list -> old_command
(** [gamepilot checkpoints ARGS] ([--program ID] anywhere, else the first arg is
    the plan folder, whatever its name) or [gamepilot checkpoint PLAN ARGS] as
    [gamepilot run] runs it. *)

val command_line : t -> string
(** [t] as a [gamepilot run] command line, args quoted where the shell needs it;
    a plan folder whose name is no path as [--plan-dir DIR]. *)

val old_command_notice : string -> t -> string
(** The line an old command prints on stderr: its [gamepilot run] form. *)

module Multi_console_flags = Multi_console_flags
(** Multi-console CLI flags ([--consoles], [--mgba-ports], [--slot-options]) and
    validation against {!Program_registry.console_spec}. *)

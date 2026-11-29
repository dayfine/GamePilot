(** Who does an action on a console (docs/design/Console-Control.md, "Owners"):
    a person or an agent session, recorded with every claim, stop, Off,
    reservation and override. *)

val env : string
(** ["GAMEPILOT_OWNER"]: the owner an agent session sets for all its commands.
*)

val current :
  ?getenv:(string -> string option) -> ?flag:string -> unit -> string
(** [--owner]'s value when given, else [$GAMEPILOT_OWNER], else the OS user
    ([$USER], or [$USERNAME] on Windows), else ["unknown"]. Empty values are
    skipped. [getenv] reads the environment ([Sys.getenv_opt]). *)

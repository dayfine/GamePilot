(** [gamepilot run PROGRAM --consoles A,B]: runs a multi-console program by its
    id ({!Frlg_link_trade.Link_trade_console} for [frlg.link_trade]). *)

val is_multi : Run_args.Multi_console_flags.t -> bool
(** Whether the flags select consoles ([--consoles] or [--mgba-ports]). *)

val run :
  string ->
  Run_args.Multi_console_flags.t ->
  string list ->
  (int, string) result
(** Runs the program with its other flags ([--options], [--daemon],
    [--runs-dir]); the exit code, or [Error] for a program with no multi-console
    runner or an unsupported flag. *)

(** Reading [gamepilot run]'s flags in an argument list, for {!Console_config}'s
    expansion of a console into its backend's flags. *)

val value : string -> string list -> string option
(** The argument after the first [key]. *)

val has : string -> string list -> bool
(** [key] is among the arguments. *)

val extract :
  string -> string list -> (string option * string list, string) result
(** [key]'s value, at most once, and the arguments without it. *)

val watch_active : string list -> bool
(** The run is watched: [--watch] or [--listen], or a Switch backend without
    [--no-watch], [--preflight] or [--replay]. *)

val has_watch_port : string list -> bool
(** [--watch-port] is given. *)

val names_backend : string list -> bool
(** A flag already says which backend: [--backend], [--capture], [--mgba-port]
    or [--replay]. *)

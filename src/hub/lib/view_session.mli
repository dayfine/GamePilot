(** The hub's {!Console_view.view_steps}: a console's facts from its claim, the
    process table and {!Console_occupant.probe}; view daemons started as the
    hub's children, their output in the temp folder. *)

val hub_view_steps : Run_manager.t -> Console_view.view_steps
(** Viewing over the hub's consoles and claims. *)

val create : Run_manager.t -> Console_view.t
(** Viewing for the hub: [gamepilot_daemon] (Repo_io.Repo_files.default_daemon)
    on the hub's listen address. *)

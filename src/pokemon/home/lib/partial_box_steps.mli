(** The console's {!Partial_box.game_steps}: {!Box_pane}'s reads and presses.
    GamePilot's own; no C++ counterpart. *)

val make : log:(string -> unit) -> Partial_box.game_steps
(** A read after 500 ms and again 300 ms later must agree, each within 2 s; a
    drop's checks within 2 s. Needs {!No_entry_mark.probes} subscribed. *)

(** A walk's dialog read over the overworld confirmed before it is taken for the
    talk. Dark tall grass reads as SV's teal dialog band (12, 49, 36) for a
    frame or two, but not while the player moves through it; a dialog stays, and
    the stick does nothing in it.

    Where it differs: the fork's dialog detector
    (Inference/Dialogs/PokemonSV_DialogDetector.cpp) reads two black strips and
    two textured borders in one frame; {!Sv_readers.Dialog_box} reads one strip,
    so this confirms it over time instead. *)

type game_steps = {
  read_dialog : unit -> bool;  (** The dialog box on a fresh frame. *)
  submit : Wire.command list -> unit;
  log : string -> unit;
}
(** What the confirmation reads and does in the game. *)

type limits = {
  reads : int;  (** 2 more reads. *)
  stick_ms : int;  (** 300 ms of forward stick before each. *)
}
(** How the dialog is confirmed. *)

val limits : limits
(** The confirmation's limits. *)

val held : game_steps -> Sv_actions.Walk_interrupt.t
(** [Talk_started] when the dialog reads on each of {!limits}' reads, each after
    the stick forward for its [stick_ms]; [Continue] (logged) when one misses.
*)

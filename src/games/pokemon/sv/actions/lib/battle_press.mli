(** The presses, waits and reads SV's battle steps share ({!Battle_steps},
    {!Battle_send_in}): a button with its hold and cooldown, a timed wait, the
    clock, the latest frame, a bounded wait for a read, and a list cursor
    stepped to a row. *)

val nav_cooldown_ms : int
(** The default cooldown after a press: 200 ms. *)

val settle_ms : int
(** How long a menu takes to settle after a press: 450 ms. *)

val poll_ms : int
(** How long a wait for a read sleeps between reads: 120 ms. *)

val submit : Wire.command list -> unit
(** Send commands and wait for them to run. *)

val press : ?cooldown_ms:int -> Wire.button -> unit
(** One press (80 ms hold), then [cooldown_ms] (default {!nav_cooldown_ms}). *)

val wait_ms : int -> unit
(** Wait [ms] with nothing pressed. *)

val now_ms : unit -> int
(** The clock, in ms. *)

val read_frame : unit -> Effects.measurements option
(** The next fresh frame's readings. *)

val wait_until : timeout_ms:int -> (unit -> 'a option) -> 'a option
(** The first [Some] from the read within [timeout_ms], polling every
    {!poll_ms}; [None] at the timeout. *)

val step_cursor : read:(unit -> int option) -> max_steps:int -> int -> bool
(** Up or Down until [read] gives the target row, at most [max_steps] presses;
    [false] when the list is unread or the row not reached. *)

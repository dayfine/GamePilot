(** Runner for a {!Watch_graph.t} (design: [docs/design/Screen-Graph.md]).

    Follows a watch graph from its initial state, tracking continuous holds per
    edge, sending advance inputs when no edge matches, logging each state
    change, and returning the reached verdict or [on_timeout]. *)

type 'sight game_steps = {
  read_sight : timeout_ms:int -> ('sight * float) option;
      (** Read the next classified sight and its timestamp in ms, waiting up to
          [timeout_ms] if frame reads block; [None] on timeout. *)
  now : unit -> float;  (** Current time in ms. *)
  wait : int -> unit;  (** Wait this many ms. *)
  send : Wire.command list -> unit;  (** Submit advance commands. *)
  log : string -> unit;  (** Log a status line. *)
}
(** What the watch runner reads and does in the game. *)

val default_read_slice_ms : int
(** Maximum wait per [read_sight] call before re-checking the deadline (500 ms).
*)

val run :
  ('state, 'sight, 'verdict) Watch_graph.t -> 'sight game_steps -> 'verdict
(** Follow [graph] from [graph.initial] until a {!Watch_graph.Finish} edge
    fires, a {!Watch_graph.Step} returns {!Watch_graph.Stop}, or
    [graph.timeout_ms] elapses. *)

(** What a flow through one kind of screen reads and presses. Its frames come as
    the reader's own type, so a test plays the game with values. *)

type 'screen game_steps = {
  await : timeout_ms:int -> ('screen -> bool) -> 'screen option;
      (** The first frame on which the check holds, the current one included and
          none skipped; [None] after the timeout. *)
  press : Wire.button -> unit;
      (** One press of the button, returning once the game had time to react. *)
  wait : int -> unit;  (** Nothing pressed for that many ms. *)
  log : string -> unit;  (** One line of the run's log. *)
}
(** The steps, over the screen's reading. *)

val live_game_steps :
  log:(string -> unit) ->
  (Effects.measurements -> 'screen) ->
  'screen game_steps
(** The steps on the console, over a reader whose probes are subscribed. [await]
    passes over a frame taken before the last input ended, so a press's effect
    shows. *)

val now : 'screen game_steps -> 'screen option
(** The current frame's reading; [None] when no frame comes. *)

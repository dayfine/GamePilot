(** What a link trade shows and keeps while it runs: each console's watch page
    gets the run's steps ({!Watch_report}: up, desk, link, seat, each trade, the
    way out) and the log lines, with the failure on the step that failed. *)

type t
(** The run's report: one page per console and the first failure. *)

val step_ids :
  stop_at_desk:bool -> save_at_desk:bool -> trades:int -> string list
(** The steps of a run in order:
    ["up"; "desk"; "link"; "seat"; "trade_1"; ...; "stand_up"; "leave"; "door";
     "save"]. *)

val make : log:(string -> unit) -> slots:string list -> string list -> t
(** Pages for these slots, not yet shown, over these steps. *)

val log : t -> slot:string -> string -> unit
(** The line, with its slot, to the run's log and the slot's page. In the slot's
    session only. *)

val step :
  t ->
  slot:string ->
  string ->
  (unit -> ('a, string) result) ->
  ('a, string) result
(** [step t ~slot id f]: step [id] is current while [f] runs, then done or
    failed. The slot's first step opens its page; the last step done, or any
    failed, ends its run there. In the slot's session only. *)

val game_steps :
  t -> slot:string -> Link_trade.game_steps -> Link_trade.game_steps
(** The game steps, each reported: a trade is one step from the slot picked to
    the trade screen's return. *)

val fail_slot : t -> slot:string -> string -> unit
(** Records a failure outside {!step} (such as a barrier timeout or
    cancellation) against the slot's last started step and ends its watch run as
    failed; a no-op if the slot already failed. In the slot's session only. *)

val failure : t -> (string * string) option
(** The slot and the step that failed first. *)

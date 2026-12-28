(** A source of ways ({!Sv_dodging.Way_source}) made up for a test: a function
    of the time, of the battles fled so far and of whether one has just begun.
*)

type asked = {
  t_ms : float;
  battles : int;  (** fled so far *)
  in_battle : bool;  (** one more has just begun *)
}

type worked_out = Sv_dodging.Way_source.worked_out = {
  asked_ms : float;
  start_ms : float;
}

type way = {
  moves : Sv_rules.Walk_args.stick_move list;
  worked_out : worked_out;
}

(** {!Sv_dodging.Way_source.answer} without its [At_the_end], its stretches all
    of sticks. *)
type answer = Nothing_new | Unknown of string | Run of way | Give_up of string

val source :
  wish:(asked -> start_ms:float -> Sv_ways.Path_sticks.camera_wish) ->
  (asked -> answer) ->
  Sv_dodging.Way_source.t
(** Counts the battles by the events it is told. *)

type asked = {
  t_ms : float;
  sent : Sent_sticks.t;
  battles : int;
  in_battle : bool;
  stands_since : float option;
}

type way = {
  moves : Sv_rules.Walk_args.stick_move list;
  worked_out : Stretch_start.worked_out;
}

type answer = Nothing_new | Unknown of string | Run of way | Give_up of string
type t = asked -> answer

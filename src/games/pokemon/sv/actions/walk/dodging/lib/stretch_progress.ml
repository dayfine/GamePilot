type t = {
  parts : Walk_stands.t;
  played_ms : int;
  tail : bool;
  tail_left : int;
  ends_facing : float;
}

let max_tail_ms = 4000
let min_tail_ms = 150

let start parts ~ends_facing =
  { parts; played_ms = 0; tail = false; tail_left = max_tail_ms; ends_facing }

let batch_begins t ~hold_ms =
  let runs_ms = t.parts.runs_ms in
  { t with played_ms = (if t.tail then runs_ms else runs_ms - hold_ms) }

let into_tail t ~ms = { t with tail = true; tail_left = t.tail_left - ms }

let onto_stands t =
  { t with parts = Walk_stands.standing_now t.parts; tail = false }

let ms_left ~hold_ms ~tail ~deg ~ms =
  let gone = if tail then ms else Sv_avoid.Line_place.progress ~deg ~ms in
  hold_ms - max 0 (min hold_ms (int_of_float gone))

let along t ~ends_facing = { t with ends_facing }

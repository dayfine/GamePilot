(** The farm's counters on the watch page: the rounds, the resets by reason, the
    items, the money and the pace. *)

val rows :
  minutes:float ->
  Money_farm.goal ->
  Money_farm.progress ->
  Wire.Watch.counter list
(** The rows to show, [minutes] into the run. A reason with no reset has no row.
*)

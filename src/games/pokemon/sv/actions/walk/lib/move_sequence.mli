(** A walk's moves (legs or stick moves) played in order, the rest skipped once
    the walk has reached its talk. *)

val play :
  stop:(unit -> bool) ->
  on_stop:(unit -> unit) ->
  ('a -> (unit, 'e) result) ->
  'a list ->
  (unit, 'e) result
(** Each move in turn; before each after the first, [stop] skips the rest, after
    [on_stop]. *)

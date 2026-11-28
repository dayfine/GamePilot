val move :
  navigate:(Wire.button -> int -> unit) -> from_row:int -> to_row:int -> unit
(** Move directly between two rows of a vertical battle menu. *)

val open_row :
  timeout_ms:int ->
  navigate:(Wire.button -> int -> unit) ->
  confirm:(unit -> unit) ->
  settle_ms:int ->
  int ->
  (unit, string) result
(** Navigate to the action row and confirm only after verifying its highlight.
*)

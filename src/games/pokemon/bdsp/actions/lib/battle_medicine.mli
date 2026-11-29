(** Use the highlighted medicine in the BDSP battle Bag. *)

val use :
  picture:Wire.box ->
  settle_ms:int ->
  timeout_ms:int ->
  (unit -> unit) ->
  (unit, string) result
(** Open the item action, select Use, and confirm the default recipient once the
    target prompt is visible. *)

(** Use the highlighted medicine in the BDSP battle Bag, or a named one found on
    the list first. *)

val use :
  picture:Wire.box ->
  settle_ms:int ->
  timeout_ms:int ->
  check:(unit -> (unit, string) result) ->
  (unit -> unit) ->
  (unit, string) result
(** Open the item action, select Use, and confirm the default recipient once the
    target prompt is visible. [check] runs before the A that opens the item's
    Use menu and again before the A on Use: its error stops there, nothing used.
*)

val use_named :
  picture:Wire.box ->
  settle_ms:int ->
  timeout_ms:int ->
  icon:Effects.template_hash ->
  Medicine_cursor.game_steps ->
  name:string ->
  first:Medicine_cursor.direction ->
  (unit -> unit) ->
  (unit, string) result
(** {!use} for the named medicine, its icon [icon] read on the list
    ({!Bdsp_readers.Medicine_list}): the cursor is moved onto it
    ({!Medicine_cursor.select}, looking [first] that way) and
    {!Medicine_cursor.check} runs before each A. *)

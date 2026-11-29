(** The BDSP battle action menu (Fight, Pokémon, Bag, Run): read the highlighted
    row ({!Bdsp_readers.Battle_hud.action_menu_row}) and confirm a row only once
    it is highlighted. New in GamePilot: the fork's BDSP catcher presses Down
    from an assumed Fight. *)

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

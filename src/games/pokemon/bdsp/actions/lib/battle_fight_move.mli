(** Use a move from the BDSP battle action menu: open Fight, move the list's
    cursor to the move, read its PP ({!Bdsp_readers.Battle_move_list}), press A
    only when some is left, and press B back to the action menu when there is
    none or when the list is still up 2 s after A. BDSP does nothing on A for a
    move with no PP left, so waiting there only times out
    (battle-catch-testing-13: Synthesis at 0/5).

    GamePilot's own module: the fork's BDSP catcher presses A unread. The move
    list's probes are subscribed while on it only. *)

val use :
  log:(string -> unit) ->
  navigate:(Wire.button -> int -> unit) ->
  tap:(Wire.button -> unit) ->
  picture:Wire.box ->
  settle_ms:int ->
  timeout_ms:int ->
  from_row:int ->
  int ->
  (Pokemon_catch.Catch_runner.executed, string) result
(** [use ... ~from_row move_slot], the list's cursor last left on the 1-based
    [from_row]: [Done] once A has taken the list down (the move started),
    [Move_refused] back on the action menu. A list that does not hold still
    within twice [settle_ms] is not read, and the move is confirmed unread;
    [Error] when Fight cannot be opened ({!Battle_action_menu.open_row}) or the
    action menu does not come back within [timeout_ms] after B. *)

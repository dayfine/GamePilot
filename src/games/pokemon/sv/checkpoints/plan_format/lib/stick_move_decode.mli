(** One stick move of a walk's ["sticks"] or ["timed_sticks"]
    ({!Sv_rules.Walk_args.stick_move}). *)

val decode :
  where:string ->
  int ->
  Yojson.Safe.t ->
  (Sv_rules.Walk_args.stick_move, string) result
(** Item [idx] of the list: [[direction, ms]] (["forward"], ["back"], ["left"]
    or ["right"]); [[degrees, ms]], the shared stick leg camera-relative at full
    tilt; [[x, y, ms]]; or [[x, y, right x, right y, ms]]. Any of them with
    ["jump"] after holds B, with ["dash"] after clicks the left stick. *)

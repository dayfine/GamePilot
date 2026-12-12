(** One stick move of a walk's ["sticks"] or ["timed_sticks"]
    ({!Sv_rules.Walk_args.stick_move}). *)

val num_of_json : Yojson.Safe.t -> float option
(** A JSON number as a float; [None] for anything else. *)

val in_unit : float -> bool
(** Whether a stick tilt is finite and in [-1, 1]. *)

val decode :
  where:string ->
  int ->
  Yojson.Safe.t ->
  (Sv_rules.Walk_args.stick_move, string) result
(** Item [idx] of the list: [[direction, ms]] (["forward"], ["back"], ["left"]
    or ["right"]); [[degrees, ms]], the shared stick leg camera-relative at full
    tilt; [[x, y, ms]]; or [[x, y, right x, right y, ms]]. Any of them with
    ["jump"] after holds B, with ["dash"] after clicks the left stick. *)

(** What a wide-gap walk ({!Dodge_sticks}) fails for, each made with the game
    steps' [failed]. GamePilot's own. *)

type 'a failed := string -> string -> 'a

val battles_allowed : Dodge_walk.setup -> int
(** More for a walk that asks its way: it has no length, and gets on after each.
*)

val too_many_battles : 'a failed -> Dodge_walk.setup -> 'a
(** [leg_interrupted]: a battle past those allowed. *)

val stalled : 'a failed -> int -> 'a
(** [leg_stalled]: still held after the sidestep, for so many ms. *)

val fell : 'a failed -> 'a
(** [leg_fell]: the player is gone from the picture. *)

val unknown_screen_ms : int
(** How long the overworld may be gone as the sticks end, with nothing known in
    its place: longer than a battle's opening or a story scene's before its
    dialog. *)

val unknown_screen : 'a failed -> 'a
(** [unknown_screen]: it was gone for that long. *)

val no_way : 'a failed -> 'a
(** [no_way]: the walk stood, and its source gave it none. *)

val keyframe_not_reached : 'a failed -> Sv_rules.Keyframe_gate.t -> 'a
(** [keyframe_not_reached]: the sticks ran out first. *)

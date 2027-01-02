(** What a dodging walk ({!Dodge_sticks}) fails for, each made with the game
    steps' [failed]. GamePilot's own. *)

type 'a failed := string -> string -> 'a

val stick_refused : 'a failed -> string -> 'a
(** [stick_refused]: a stick no batch can hold, for this reason. *)

val way_lost : 'a failed -> string -> 'a
(** [way_lost]: the walk's source gave up, for this reason. *)

val no_scene : 'a failed -> 'a
(** [way_lost]: the way was run to its end, where a scene had to come. *)

val battles_allowed : Dodge_walk.state -> int
(** How many wild battles the walk goes on after. More for one that asks its
    way, whose source may say where to run after each. *)

val too_many_battles : 'a failed -> Dodge_walk.state -> 'a
(** [leg_interrupted]: a battle past those allowed. *)

val unknown_screen_ms : int
(** How long the overworld may be gone as the sticks end, with nothing known in
    its place: longer than a battle's opening or a story scene's before its
    dialog. *)

val unknown_screen : 'a failed -> 'a
(** [unknown_screen]: it was gone for that long. *)

val fell : 'a failed -> 'a
(** [fell]: a separation dialog appeared on a black screen off the overworld. *)

val no_way : 'a failed -> 'a
(** [no_way]: the walk stood, and its source gave it none. *)

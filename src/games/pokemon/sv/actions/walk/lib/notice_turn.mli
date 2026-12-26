(** The turn a wide-gap walk takes from a wild Pokémon that notices it, comes at
    it or was just fled from, held as {!Alert_escape} holds one. GamePilot's
    own. *)

open Dodge_walk

val fleeing : Alert_escape.t -> Planned_dodge.t -> t_ms:float -> bool
(** Whether the walk runs from a "!", by either way of dodging. *)

val noticed :
  watch ->
  state:state ->
  t_ms:float ->
  stick:float * float ->
  seen ->
  Alert_escape.t
(** The watch's escape after a frame. *)

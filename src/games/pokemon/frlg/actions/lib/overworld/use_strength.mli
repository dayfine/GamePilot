(** Strength turned on at a boulder: A on it, its question answered and its
    message closed, mashed. A taps through "Would you like to use STRENGTH?"
    (the cursor starts on YES) until the box closes; the field effect shows the
    Pokémon with no box; then B taps through "... used STRENGTH!" until that box
    closes, and the push starts at once. B, not A, closes the message: an A that
    lands just after it closed would start the boulder's script again ("STRENGTH
    made it possible to move boulders around."). Each mash stops on the first
    frame with no box, where the fork and the talk settle waited for a 5 s
    quiet. *)

val box_ms : int
(** 3000: from A to the question's box; none means no boulder. *)

val effect_ms : int
(** 5000: from the question's close to the message's box, the field effect. *)

val mash_ms : int
(** 10000: the longest a box is mashed before the action fails. *)

val use : log:(string -> unit) -> Grid_geometry.Direction.t -> unit
(** From facing the boulder to the overworld with Strength on. Fails the action
    ([boulder_push]) when A shows no box or a box does not close. With no
    message after the question (Strength was already on), logs it and goes on.
*)

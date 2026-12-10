(** Strength turned on at a boulder, mashed: A on it, A taps through "Would you
    like to use STRENGTH?" (the cursor starts on YES) until its box closes,
    then, after the field effect, B taps through "... used STRENGTH!" until that
    box closes. Each mash stops on the first frame with no box, where the fork
    and the talk settle waited for a 5 s quiet. *)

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

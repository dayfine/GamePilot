(** The camera's tilt, from how wide the player's red pack stands in the last
    second's pictures: the camera comes nearer as it looks up. A wrong tilt puts
    a Pokémon ({!Tilted_camera}) seconds nearer or farther. GamePilot's own. *)

type t
(** The widths read, and the tilt they gave last. *)

val unread : t
(** Before any picture. *)

val seen : t -> t_ms:float -> float option -> t
(** After a picture at [t_ms] with the pack this wide, or not read. *)

val tilt : t -> float option
(** Degrees down, by the middle width of the last second; the last one found
    while too few pictures show the pack, none before that. A few that disagree
    with each other do not change it. *)

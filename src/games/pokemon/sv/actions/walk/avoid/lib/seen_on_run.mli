(** What a frame of a walk shows of the ground and the wild Pokémon around the
    player. GamePilot's own. *)

type t = {
  things : Things_seen.t option;
      (** none when the frame's picture was not looked at, which says nothing of
          what is there *)
  ground : Ground_centering.reading option;
      (** how free the ground ahead and to each side is; none when not read *)
  ground_motion : Visual_stall.bands;
      (** how the ground beside the player moves ({!Wall_turn}) *)
}
(** One frame. *)

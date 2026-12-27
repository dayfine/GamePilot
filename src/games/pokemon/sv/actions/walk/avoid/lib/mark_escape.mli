(** What a walk does once a wild Pokémon shows a "!": turn away from it by the
    angle that keeps clear of it, planned from where it stands. When none does,
    by the widest that puts the battle off, or run on and let the battle come. A
    place not read gets the widest turn of all or none. GamePilot's own. Turns
    are degrees from the unturned stick, positive to the right. *)

type t
(** What was planned, and until when. *)

(** What to do about the Pokémon. *)
type plan =
  | Turn of float  (** away from the Pokémon, held *)
  | Run_on  (** no turn that is free helps against its run *)

type look = {
  bearing : float;  (** the mark, right of the unturned stick, degrees *)
  marked : Overworld_camera.pokemon option;
      (** the Pokémon under the mark, along the unturned stick; none when it was
          not read *)
  held : float;  (** the turn the walk holds *)
  off_line : float;  (** the walk right of its line, seconds of running *)
  room : Held_dodge.room;  (** from everything else *)
  turn : float -> after:float -> float;
      (** how the way turned so runs on ({!Free_way.turn}) *)
}
(** A picture with a mark. *)

val calm : t
(** No Pokémon has noticed the player. *)

val noticed : t -> restarted:float -> t_ms:float -> look option -> t
(** The state after a picture, the unturned stick turned [restarted] in all
    ({!Sv_motion.Walk_pose.restarted}). A plan holds while a mark shows and 1.5
    s after; while turning, a mark on the side turned to, within 45 degrees of
    the way run, is another's: planned anew. *)

val plan : t -> restarted:float -> t_ms:float -> plan option
(** What holds now, its turn from where the unturned stick points now; none with
    no mark lately. *)

val turning : t -> t_ms:float -> bool
(** Whether that is a turn. *)

(** What a walk does once a wild Pokémon shows a "!" ({!Sv_readers.Alert_mark}):
    turn away from it by the angle that keeps clear of it, planned from where it
    stands. When none does, by the widest that puts the battle off, or run on
    and let the battle come. GamePilot's own. Turns are degrees from the
    unturned stick, positive to the right. *)

type t
(** What was planned, and until when. *)

(** What to do about the Pokémon. *)
type plan =
  | Turn of float  (** away from the Pokémon, held *)
  | Run_on
      (** no turn helps against its run: only the place it stands at is kept
          clear of ({!Planned_dodge}) *)

type look = {
  mark : Sv_readers.Alert_mark.mark;
  marked : Overworld_camera.pokemon option;
      (** the Pokémon under the mark, along the unturned stick; none when the
          reader does not see it *)
  held : float;  (** the turn the walk holds *)
  off_line : float;  (** the walk right of its line *)
  room : float -> float;
      (** the room a turn has from everything else ({!Dodge_ways.room}) *)
  turn : float -> after:float -> float;
      (** how the way turned so runs on ({!Free_way.turn}) *)
}
(** A picture with a mark. *)

val on_new_line : t -> turn:float -> t
(** With [turn] degrees added to the turn held, for a changed unturned stick. *)

val calm : t
(** No Pokémon has noticed the player. *)

val noticed : t -> t_ms:float -> look option -> t
(** The state after a picture at [t_ms]. The mark counts once two pictures close
    together show it. The plan made then is held while the mark shows and 1.5 s
    after; a mark on the side turned to is another Pokémon, planned for anew. *)

val plan : t -> t_ms:float -> plan option
(** What holds now; none with no mark lately. *)

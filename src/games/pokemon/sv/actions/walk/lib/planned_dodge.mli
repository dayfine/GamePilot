(** Dodging wild Pokémon with few, held turns: one early turn from a Pokémon on
    the walk's own way ({!Held_dodge}), and one from a Pokémon that shows a "!"
    ({!Mark_escape}); with neither, the walk's own way. It takes the place of
    {!Pokemon_dodge}'s turn and {!Alert_escape}'s. GamePilot's own. *)

type t
(** The Pokémon seen and the turns planned for them. *)

type picture = {
  t_ms : float;
  stick : float * float;  (** the unturned stick *)
  held : float;  (** the turn the walk holds *)
  pokemon : Sv_readers.Overworld_pokemon.sighting list;
  marks : Sv_readers.Alert_mark.mark list;
  doubtful : Sv_readers.Overworld_pokemon.sighting list;
      (** places where something still is, if not read as a Pokémon: one
          believed there is not forgotten, and none is made of it *)
  curious : Sv_readers.Curious_mark.mark list;
      (** a "?" shows where a Pokémon the reader misses stands *)
  ground : Free_way.look;
      (** asked only where the leg's room was not measured *)
  pack_width : float option;  (** the player's, which tells the tilt *)
}
(** What one picture shows, and how the walk ran. *)

type leg = {
  tilt : float;
      (** how far down the camera looks, degrees, until a picture reads it *)
  room : Free_way.measured;  (** the free ground beside the line *)
}
(** The leg a walk runs. *)

val calm : t
(** Nothing seen. *)

val moved : t -> walk:Pokemon_dodge.t -> dt_ms:float -> t
(** The Pokémon [dt_ms] on, the walk now at [walk]. *)

val seen : t -> leg:leg -> walk:Pokemon_dodge.t -> picture -> t
(** After a picture. *)

val on_new_line :
  t -> from:Pokemon_dodge.t -> walk:Pokemon_dodge.t -> turn:float -> t
(** The Pokémon kept, and the turn held, when the walk of [from] is now [walk]
    against a new line: the unturned stick changes, and [turn] degrees more keep
    the way run. *)

val standing : t -> t
(** The walk has come to its stand: nothing is dodged from there. *)

val turn : t -> leg:leg -> walk:Pokemon_dodge.t -> t_ms:float -> float option
(** The turn planned, or the one beside the line once the room is used up; none
    to run the walk's own way. *)

val own_turn : t -> walk:Pokemon_dodge.t -> float
(** The turn with none planned: back to the line after a dodge, else none, as
    the recorded sticks make the line's own bends. *)

val out_of_room : t -> leg:leg -> walk:Pokemon_dodge.t -> held:float -> bool
(** Whether the turn held now takes the walk past its leg's room. *)

val escaping : t -> t_ms:float -> bool
(** Whether the turn is from a "!". *)

val dodging : t -> bool
(** Whether a dodge of one on the walk's way is held. *)

val believed : t -> walk:Pokemon_dodge.t -> Overworld_camera.pokemon list
(** The Pokémon believed in, from the player as the unturned stick points. *)

val away : t -> bool
(** Whether a turn took the walk off its line and it is not back yet. *)

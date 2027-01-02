(** Dodging wild Pokémon with few, held turns: one early turn from a Pokémon on
    the walk's own way ({!Held_dodge}), and one from a Pokémon that shows a "!"
    ({!Mark_escape}); with neither, the walk's own way. All is kept on the
    walk's plane, so a new stretch of its sticks changes none of it. GamePilot's
    own. *)

type t
(** The Pokémon seen, the player's pace, and the turns planned. *)

type ground = {
  room : Free_way.measured;
      (** the free ground known beside the line; where there is none, the
          picture's own ground says which side is blocked *)
  rocks : Rock_room.points;  (** ground not to run on, as seen on the way *)
  known : Rock_room.points;  (** the same, as known before the walk *)
}
(** The ground around the walk's line, on its plane. *)

val start : ?companions:bool -> Sv_motion.Loop_delays.t -> t
(** Nothing seen, by a walk whose sticks come this late. With [companions],
    objects seen directly ahead at the start of the walk are placed in
    continuity as friendly companions that do not need dodging. *)

val moved : t -> walk:Line_place.t -> dt_ms:float -> t
(** The Pokémon and the player's pace [dt_ms] on, the walk now at [walk]. *)

val seen :
  t ->
  ground:ground ->
  walk:Line_place.t ->
  t_ms:float ->
  stick:float * float ->
  held:float ->
  Things_seen.t ->
  t
(** After a picture, seen by a walk that holds the turn [held] from the unturned
    [stick]. *)

val carried :
  t -> from:Sv_motion.Plane_frame.t -> onto:Sv_motion.Plane_frame.t -> t
(** {!Pokemon_tracks.carried} for the Pokémon seen, and the same for the
    player's pace. *)

val standing : t -> t
(** The walk has come to its stand: nothing is dodged from there. *)

val turn : t -> ground:ground -> walk:Line_place.t -> t_ms:float -> float option
(** The turn planned, or the one beside the line once the room is used up; none
    to run the walk's own way. *)

val own_turn : t -> ground:ground -> walk:Line_place.t -> float
(** The turn with none planned. While {!away}, back to the line, more steeply
    when known ground lies on that way, at most as wide as {!Line_place.turns}.
    Otherwise none, as the recorded sticks make the line's own bends. *)

val out_of_room : t -> ground:ground -> walk:Line_place.t -> held:float -> bool
(** Whether the turn held now takes the walk past its room. *)

val escaping : t -> t_ms:float -> bool
(** Whether the turn is from a "!". *)

val dodging : t -> bool
(** Whether a dodge of one on the walk's way is held. *)

val believed : t -> walk:Line_place.t -> Overworld_camera.pokemon list
(** The Pokémon believed in, from the player as the unturned stick points. *)

val away : t -> bool
(** Whether the walk turns from a Pokémon, or is off its line and not back yet,
    whatever took it off. *)

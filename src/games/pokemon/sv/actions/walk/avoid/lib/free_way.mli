(** The way a dodge runs: turned from the unturned stick until it is as far off
    the walk's line as the ground is free, then on beside the line. Distances
    are seconds of running, turns degrees, positive to the right. GamePilot's
    own. *)

type room = { left : float; right : float }
(** How far off its line a walk may go to either side. *)

type measured = { left_room : float option; right_room : float option }
(** The free ground known to either side of the line; none where it is not
    known. *)

val not_measured : measured
(** Neither side known. *)

val within : measured -> Sv_rules.Route_legs.beside -> measured
(** The same with no room on a side where the player
    {!Sv_rules.Route_legs.can_fall}. *)

type look = { left_blocked : bool; right_blocked : bool }
(** The sides on which a picture shows no ground to run on. *)

val body : float
(** The player's own half width. *)

val seen_room : measured -> look -> room
(** Each side's measured room less the player's own half width, at least 0,
    whatever the picture shows; without one, enough to pass one Pokémon on the
    line, and next to none when blocked. *)

type t = { pose : Sv_motion.Walk_pose.t; room : room }
(** Where the walk is, and its room. *)

val turn : t -> float -> after:float -> float
(** The turn held [after] this long on the way turned by so many degrees: that,
    or {!along_edge}'s once the room on the side it drifts to is used up. *)

val along_edge : t -> float -> float
(** That turn once the room is used up: along the line, a little back in when
    the walk is past the edge the turn drifts to. One that already runs along
    the line stays as it is, also past an edge. *)

val at_edge : t -> float -> after:float -> was:bool -> bool
(** Whether the way turned so uses up its room within [after]; once it did
    ([was]), until the walk is clearly back inside. *)

val beside_line : t -> float * float -> float -> after:float -> float * float
(** Where the way turned so is then, from a place beside the line: how far on
    along it, and how far off it, to the right. Once the room is used up it
    keeps its distance to the line: the little back in is left out. *)

val on_plane : t -> float * float -> Sv_motion.Recorded_path.point
(** Such a place on the walk's plane, so far on from the walk: beside the line
    as it runs there, also past a bend. *)

val place : t -> float -> after:float -> Sv_motion.Recorded_path.point
(** Where {!beside_line} is then from the walk's own place, on its plane. *)

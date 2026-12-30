(** How far the ground goes on, each way from the player. GamePilot's own. *)

(** What ends the ground one way. *)
type found =
  | Blocked  (** something too steep and too high to run up stands there *)
  | Drop
      (** the ground falls away steeply, or lies 0.45 or more below the feet: a
          long gentle way down ends so too *)
  | Edge  (** no ground shows for a while, as behind a crest, then some does *)
  | Clear
      (** as far as any ground shows that way, and at most 3.8, the farthest
          that is looked at *)
  | Unseen
      (** no ground shows near the player, or only ground far from the height of
          the feet *)

type way = {
  turn : float;  (** in degrees, to the right of the camera *)
  found : found;
  at : float;  (** how far off, as in {!Seen_points}; 0 if [Unseen] *)
}
(** One way from the player. *)

val read : Ground_points.point list -> way list
(** Every 5 degrees from 60 to the left to 60 to the right. What stands less
    than 0.8 ahead and 0.35 aside is taken for the player's own body, so a rock
    there is not seen. *)

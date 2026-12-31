(** Where the middle of the open ground lies about a heading, over several
    pictures. GamePilot's own. *)

val toward : Way_shown.t list -> aim:float -> ahead:float -> float option
(** The heading [aim], drawn to where the ground about it goes on farthest and
    was safe to run on: away from a rock, a wall and a drop alike. Degrees to
    the right of [ahead], like [aim]. [None] if too little ground was seen. *)

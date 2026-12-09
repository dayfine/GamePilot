(** One step of a Team Star base's Star Barrage, as the fork's scripted Let's Go
    loop (checkpoint 33 in PokemonSV_AutoStory_Segment_15.cpp) writes it: walk
    forward, turn the camera, or send the lead out with Let's Go. *)

(** A barrage step. *)
type t =
  | Hold of int
      (** A plan's [["hold", ms]]: the left stick forward for [ms], then 800 ms
          centred, as the fork's barrage walks. *)
  | Face of float
      (** A plan's [["face", deg]]: turn the camera to a compass heading
          (degrees clockwise from north; the fork gives its turns as
          counter-clockwise radians). *)
  | Lets_go
      (** A plan's [["lets_go"]]: R, which sends the lead out to fight the
          Pokémon ahead, then the barrage's wait. *)
  | Wait of int
      (** A plan's [["wait", ms]]: nothing pressed for [ms], for a script that
          waits between moves other than after each Let's Go. *)

val to_string : t -> string
(** ["hold 2000"], ["face 188.0"], ["lets_go"] or ["wait 8000"]. *)

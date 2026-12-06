(** One step of a Team Star base's Star Barrage, as the fork's scripted Let's Go
    loop (checkpoint_33 in PokemonSV_AutoStory_Segment_15.cpp) writes it: walk
    forward, turn the camera, or send the lead out with Let's Go. *)

(** A barrage step. *)
type t =
  | Hold of int
      (** A plan's [["hold", ms]]: the left stick forward for [ms], as the
          fork's [pbf_move_left_joystick(context, {0, +1}, ms, 800ms)]. *)
  | Face of float
      (** A plan's [["face", deg]]: turn the camera to a compass heading
          (degrees clockwise from north), as the fork's
          [direction.change_direction] (counter-clockwise radians). *)
  | Lets_go
      (** A plan's [["lets_go"]]: R, which sends the lead out to fight the
          Pokémon ahead, then the barrage's wait. *)

val to_string : t -> string
(** ["hold 2000"], ["face 188.0"] or ["lets_go"]. *)

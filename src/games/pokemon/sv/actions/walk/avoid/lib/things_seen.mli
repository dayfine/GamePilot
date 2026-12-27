(** What one picture shows a walk must keep away from, on the ground from the
    player. It names no reader and no pixel; {!Planned_dodge} steers by it.
    GamePilot's own. *)

type place = Overworld_camera.pokemon
(** Ahead along the camera's view and to the right of it, seconds of running. *)

type alert = {
  bearing_deg : float;  (** right of straight on in the picture *)
  under : place option;
      (** where that Pokémon stands; none when it was not read *)
}
(** A wild Pokémon that has noticed the player. *)

type t = {
  pokemon : place list;
      (** read as wild Pokémon: one reading alone is not believed yet *)
  certain : place list;
      (** wild Pokémon for certain, none of them in [pokemon] *)
  doubtful : place list;
      (** where something still is, if not read as a Pokémon: one believed there
          is not forgotten, and none is made of it *)
  alert : alert option;  (** the nearest one *)
  sides : Free_way.look option;
      (** the sides that show no ground to run on; none when that was not read:
          neither counts as blocked then *)
}
(** All of one picture. An empty list says that none is in view. *)

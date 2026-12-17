(** What the meadow simulator walks: the plane's hazards and waypoints, a plan's
    timed-sticks legs, and the scenes of things standing in the meadow, all read
    from their JSON files. *)

type plane = {
  hazards : Meadow_world.hazard list;
  waypoints : (string * Meadow_world.vec) list;
}
(** An area's plane file ([*.plane.json]): its hazards and named waypoints. *)

val plane_of_json : Yojson.Basic.t -> plane
(** A plane file read. *)

val legs_of_json : Yojson.Basic.t -> Meadow_run.leg list
(** A plan file's events with timed sticks, in order, as legs. *)

type scene = {
  name : string;
  note : string;
  things : unit -> Meadow_world.thing list;  (** fresh things each run *)
}
(** One arrangement of Pokémon and friends on the plane. *)

val scenes_of_json :
  ?charge_ms:float -> charge:float -> Yojson.Basic.t -> scene list
(** A scenes file ([*.scenes.json]) read; a Pokémon that notices the player
    charges at [charge] times the player's speed. *)

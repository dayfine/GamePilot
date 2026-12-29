(** The way between the ship and the octopus: landing on the island, the walk
    through the cave, and the walk back to the boat after a battle. The walks
    are {!Timed_walk}s; the landmark at each end is read. *)

type game_steps = {
  field : Octopath0_readers.Field_place.t Game_screen.game_steps;
      (** The places, read and pressed. *)
  push_north : int -> unit;  (** The left stick up for that many ms. *)
  walk : Timed_walk.leg list -> unit;  (** Plays a walk to its end. *)
}
(** What the trips read and do. *)

type walks = {
  to_octopus : Timed_walk.leg list;  (** From the landing to the battle. *)
  to_boat : Timed_walk.leg list;
      (** From the octopus to the boat, with A at its end. *)
}
(** The two recorded walks. *)

val load_walks : unit -> (walks, string) result
(** The walks from the game's assets. *)

val live_game_steps : log:(string -> unit) -> game_steps
(** The trips on the console; {!Octopath0_readers.Field_place}'s probes must be
    subscribed. *)

val to_octopus : game_steps -> walks -> (unit, string) result
(** From the ship south of the island: sails up until 登陸 shows, lands and walks
    into the octopus. The battle is starting when it returns. *)

val to_ship : game_steps -> walks -> (unit, string) result
(** From where a battle leaves the party to the ship, where the game saves. *)

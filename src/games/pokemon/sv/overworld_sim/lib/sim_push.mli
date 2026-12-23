(** A fled battle's push in the overworld simulator: GamePilot's own, to test a
    walk that must find its place again. *)

val push : Sim_world.t -> unit
(** A battle's push: the Pokémon touching the player gone, and the player moved
    1 to 3 s some random way that crosses no drop, rock or wall (left in place
    after 8 tries). *)

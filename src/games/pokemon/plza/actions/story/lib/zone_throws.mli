(** The zone catches at one stop: throws at the chosen target, the wild battles
    a throw or the stop brings, and the camera. Ported from
    PokemonLZA_AutoStoryCatches.cpp.

    Where it differs: the fork races the throw against a party bar watcher (the
    bar at the target count for 250 ms ends it at once). The party count takes
    two frames here ({!Steps.game_steps.read_party_slots}), so the throw's
    inputs (ZL 500 ms, ZL and ZR 1.5 s) are sent, then the count is read over
    the throw's 8 s: reaching the target on reads 250 ms apart ends it there. *)

type stop_outcome = {
  throws : int;  (** throws made at the stop *)
  caught : bool;  (** a throw caught the target *)
  party_reached : bool;  (** the party bar showed the target count *)
}
(** How the stop ended. *)

val catch_at_stop :
  Steps.game_steps -> spot:string -> max_throws:int -> party:int -> stop_outcome
(** Up to 4 tries at the stop, until caught or [max_throws]: a wild battle on is
    fought back; else the camera sweeps for a lock-on and the target chosen from
    the plates ({!Zone_aim}) is approached and thrown at. [party] is the count
    the party bar reaches on a catch. *)

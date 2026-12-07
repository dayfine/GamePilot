(** A lock-on found by sweeping the camera: ported from
    PokemonLZA_LockOnSweep.cpp. Each of [rounds] rounds turns the camera at
    ([camera_x], 0) with ZL mashed, then holds ZL; the first read with a move
    symbol (ZL locked on) ends the sweep. With no lock-on, L puts the camera
    behind the player.

    Where it differs: the fork's watcher wants a symbol held 100 ms; here the
    first read with one ends the sweep, as {!Lock_on}. *)

val run : Steps.game_steps -> camera_x:float -> rounds:int -> bool
(** The sweep; whether the move symbols showed. *)

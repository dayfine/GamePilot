(** A run straight ahead to a gate's A prompt, the plan's [run_to_gate]: ported
    from PokemonLZA_AutoStoryConsoleActions.cpp over the run toward a gate's A
    prompt in PokemonLZA_BasicNavigation.cpp. The stick ahead with B held until
    an A prompt shows on two slices in a row; a day/night change (the party bar
    gone) waits for free control and runs once more. [gate_not_reached] with no
    prompt in [timeout_ms].

    Where it differs: the fork holds the stick in one press its watchers cut
    short; this runs in 250 ms slices with a screen read after each. *)

val run :
  Walk.game_steps -> timeout_ms:int -> (unit, Engine_run.Failure.cause) result
(** The run to the gate's prompt, as above. *)

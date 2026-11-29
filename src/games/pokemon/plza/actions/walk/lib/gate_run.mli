(** A run straight ahead to a gate's A prompt, the plan's [run_to_gate]: ported
    from PokemonLZA_AutoStoryConsoleActions.cpp over the run toward a gate's A
    prompt in PokemonLZA_BasicNavigation.cpp, 03.09's run to Wild Zone 1's gate.
    The stick ahead with B held, for up to [timeout_ms], until an A prompt shows
    on two slices in a row: reached. A prompt on one slice alone can be a person
    passed on the way (Taunie's "(A) Talk" beside Wild Zone 1's gate, 2026-11-28
    on console B): the run goes on past them, while the gate holds the player at
    its own prompt. When the party bar has been gone 400 ms (a day/night change
    stops the run, as the fork's watcher for the party bar going reads it), it
    waits for free control ({!Free_control_wait}) and runs once more; then, or
    with no prompt in time, [gate_not_reached].

    Where it differs: the fork holds the stick in one press its watchers cut
    short; this holds it in 250 ms slices with a screen read after each, so it
    stops up to a slice later. The prompt counts on two reads a slice apart (the
    fork's watcher wants it 200 ms) and over the story screen's prompt box (0.3,
    0.2, 0.4, 0.65; the fork's is 0.7 high). The bar gone is the party bar
    ({!Walk_screen.t.player_can_move}: its D-pad marker or its empty last slot),
    where the fork reads the marker alone. *)

val run :
  Walk.game_steps -> timeout_ms:int -> (unit, Engine_run.Failure.cause) result
(** The run to the gate's prompt, as above. *)

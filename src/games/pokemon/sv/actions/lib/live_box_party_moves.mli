(** Live wiring for {!Box_party_moves}: {!Sv_readers.Box_screen}'s probes
    subscribed and read from fresh frames, and the presses with the fork's holds
    and cooldowns (PokemonSV_BoxRoutines.cpp, PokemonSV_BoxDetection.cpp: D-pad
    160/240 ms, Y, A and B 480/480 ms, L and R 480/800 ms). *)

val box_game_steps : log:(string -> unit) -> Box_party_moves.game_steps
(** The Switch's reads and presses; each read waits up to 2 s for the box
    screen. Use inside {!with_probes}. *)

val with_probes : picture:Wire.box -> (unit -> 'a) -> 'a
(** Run with {!Sv_readers.Box_screen.probes} subscribed. *)

val deposit :
  log:(string -> unit) ->
  picture:Wire.box ->
  box:int ->
  row:int ->
  (int, string) result
(** {!Box_party_moves.deposit} on the Switch, the box screen open. *)

val withdraw :
  log:(string -> unit) ->
  picture:Wire.box ->
  box:int ->
  row:int ->
  count:int ->
  (unit, string) result
(** {!Box_party_moves.withdraw} on the Switch, the box screen open. *)

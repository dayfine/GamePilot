(** On the map, the fly to the flypoint under the cursor, as the fork's fly from
    the map with its check for the "Fly here" row (fly_to_overworld_from_map in
    PokemonSV_WorldNavigation.cpp): {!Overworld_menu.fly} and
    {!Overworld_menu.fly_here} end with it. *)

type screen = {
  overworld : bool;  (** {!Sv_readers.Overworld.shown}. *)
  map : Sv_readers.Map_screen.t;  (** {!Sv_readers.Map_screen.read}. *)
  place_menu : Sv_readers.Map_place_menu.t;
      (** {!Sv_readers.Map_place_menu.read}: the menu A opens at the cursor. *)
}
(** What the fly reads. *)

type game_steps = {
  read_screen : unit -> screen;
  snap_to_pokecenter : unit -> unit;
      (** The cursor put on the nearest Pokémon Center icon
          ({!Pokecenter_snap.run}). *)
  submit : Wire.command list -> unit;
  now : unit -> float;  (** The daemon's clock, ms. *)
  failed : string -> string -> Engine_run.Failure.cause;
      (** A failure of that kind with that text, as the checkpoint words it. *)
  log : string -> unit;
}
(** What the fly reads and does in the game. *)

val fly :
  game_steps -> snap_again:bool -> (unit, Engine_run.Failure.cause) result
(** A (1.2 s after), then up to 2 s for a menu at the cursor (read once the
    map's frame has gone); while none opens and the map still shows, A again, at
    most 3 presses (else [fly_failed]). A menu with no "Fly here" (the cursor is
    off a flypoint) fails as [fly_failed], where the fork returns false to its
    caller; with [snap_again] it is first closed with B (480 ms, 800 ms after,
    as the fork's fly to a Pokémon Center closes it), the map awaited 2 s (else
    [fly_failed]), the cursor snapped onto the nearest Pokémon Center and the
    menu opened once more. On "Fly here", A on it and A on "Fly to this spot?"
    (1.2 s apart), then up to 30 s for the overworld (else [fly_failed]). The
    fork presses each A as it sees the menu and the prompt, and waits 2 minutes.
*)

(** The roamer search's travels: from Celio's west to Vermilion by the Seagallop
    ferry, and from anywhere outdoors in Kanto to Route 1's edge by a Fly to
    Pallet Town, with a Repel used there. Ported from
    [travel_from_celio_to_kanto], [travel_to_route1] and [use_repel] in
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_RngNavigation.cpp], with
    the Pokémon Center exit of [PokemonFRLG_Navigation.cpp]. Every step runs
    under {!Menu_input.run}: a step that does not come fails as [roamer_travel].
*)

val hold : ?release_ms:int -> Wire.button -> hold_ms:int -> unit
(** One D-pad hold, then [release_ms] (300 by default, the fork's). *)

val stopped : Wire.command list -> stop:(Effects.measurements -> bool) -> bool
(** The commands raced against [stop]: true when [stop] held first. *)

val use_repel : log:(string -> unit) -> string list -> unit
(** The first of the Repels the bag holds, used and its boxes closed; nothing
    for an empty list. *)

val travel_from_celio_to_kanto : log:(string -> unit) -> unit
(** From Celio's west after his last line: out of the Center and the ferry to
    the Vermilion docks. *)

val travel_to_route1 :
  log:(string -> unit) ->
  fly_slot:int ->
  repels:string list ->
  Roamer_fly.start option ->
  unit
(** Fly to Pallet Town by party slot [fly_slot], its cursor tapped from the
    start's cell ({!Roamer_fly}) or, with none known, homed to the map's corner;
    a Repel ({!use_repel}), then the walk to Route 1's edge. *)

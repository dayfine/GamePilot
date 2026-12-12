(** The roamer search's travels: from Celio's west to Vermilion by the Seagallop
    ferry, from anywhere outdoors in Kanto to Celadon City by Fly, and the
    Repel. Ported from [travel_from_celio_to_kanto], the Fly of
    [travel_to_route1] and [use_repel] in
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_RngNavigation.cpp], with
    the Pokémon Center exit of [PokemonFRLG_Navigation.cpp]. Every step runs
    under {!Menu_input.run}: a step that does not come fails as [roamer_travel].
*)

val hold : ?release_ms:int -> Wire.button -> hold_ms:int -> unit
(** One D-pad hold, then [release_ms] (300 by default, the fork's). *)

val stopped : Wire.command list -> stop:(Effects.measurements -> bool) -> bool
(** The commands raced against [stop]: true when [stop] held first. *)

val use_repel : log:(string -> unit) -> string list -> string option
(** The first of the Repels the bag holds, used and its boxes closed, and its
    name; nothing for an empty list. *)

val travel_from_celio_to_kanto : log:(string -> unit) -> unit
(** From Celio's west after his last line: out of the Center and the ferry to
    the Vermilion docks. *)

val fly_to_celadon : log:(string -> unit) -> fly_slot:int -> unit
(** Fly to Celadon City by party slot [fly_slot]: the player lands below its
    Pokémon Center's door, facing down. *)

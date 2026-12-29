(** The gifts the [frlg.gift_rng] program claims, by species: where each is and
    the {!Gift_dialog} it is received through. The run option [target] names
    one. A Game Corner prize's row and price are its game's ({!Game_corner}).

    GamePilot's own table; the gifts are pret's (pokefirered
    [data/maps/<map>/scripts.inc]), their presses the fork's. Not
    {!Frlg_rng.Gift_target}, the shiny advance a claim is timed for. *)

type t = {
  species : string;  (** The species slug, the option's value. *)
  place : string;  (** Where it is, for the player. *)
  dialog : Gift_dialog.t;  (** The dialog it is received through. *)
}
(** One gift. *)

val all : t list
(** The Game Corner prizes of both games (Abra, Clefairy, Dratini, Scyther
    (FireRed), Pinsir (LeafGreen), Porygon), then Hitmonchan, Hitmonlee,
    Omanyte, Kabuto, Aerodactyl, Lapras, Eevee and the starters Bulbasaur,
    Squirtle and Charmander. *)

val ids : string list
(** Every gift's species, in {!all}'s order: the option's values. *)

val target_declared : Run_options.declared
(** The [target] option as [frlg.gift_rng] declares it: optional, one of {!ids}.
*)

val find : string -> t option
(** The gift of this species. *)

val describe : t -> string
(** ["hitmonchan (Saffron City Dojo, talk to its Poke Ball and answer YES)"]. *)

val of_species : string -> (t, string) result
(** {!find}; [Error] names every gift for an unknown species. *)

val arg :
  options:Run_options.t ->
  where:string ->
  Json_field.obj ->
  (string * t option, string) result
(** An action's ["species"], and with ["species_option"] (a run option's key)
    that option's value when the run gives one, else the plan's species, which
    must be a gift ({!of_species}): the species, and its gift when
    ["species_option"] is given. *)

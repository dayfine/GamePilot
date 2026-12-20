(** The FireRed gifts the [frlg.gift_rng] program claims, by species: where each
    is and how it is received (a Celadon Game Corner prize, by its row and
    price, or another gift's {!Gift_dialog}). The run option [target] names one.

    GamePilot's own table; the gifts and prizes are pret's (pokefirered
    [data/maps/<map>/scripts.inc]: the prize rows and coin prices of
    [CeladonCity_GameCorner_PrizeRoom], FireRed's), their presses the fork's.
    Not {!Frlg_rng.Gift_target}, the shiny advance a claim is timed for. *)

type prize = {
  row : int;  (** The prize list's row, from 0 (Abra). *)
  coins : int;  (** Its price in coins. *)
}
(** A Game Corner prize. *)

(** How the gift is received. *)
type how =
  | Prize of prize
      (** From the Game Corner prize clerk ({!Gift_dialog.Prize_counter}). *)
  | Dialog of Gift_dialog.t
      (** Through this dialog (never {!Gift_dialog.Prize_counter}). *)

type t = {
  species : string;  (** The species slug, the option's value. *)
  place : string;  (** Where it is, for the player. *)
  how : how;
}
(** One gift. *)

val all : t list
(** The Game Corner prizes in {!Game_corner.fire_red_prizes}' order and rows
    (Abra, Clefairy, Dratini, Scyther, Porygon), with their prices, then
    Hitmonchan, Hitmonlee, Omanyte, Kabuto, Aerodactyl, Lapras, Eevee, the
    starters Bulbasaur, Squirtle and Charmander, and the Water Labyrinth's
    Togepi egg. *)

val ids : string list
(** Every gift's species, in {!all}'s order: the option's values. *)

val target_declared : Run_options.declared
(** The [target] option as [frlg.gift_rng] declares it: optional, one of {!ids}.
*)

val find : string -> t option
(** The gift of this species. *)

val dialog : t -> Gift_dialog.t
(** The dialog the gift is received through. *)

val prize_row : t -> int
(** The prize list's row for a prize; 0 for any other gift (which reads none).
*)

val describe : t -> string
(** ["hitmonchan (Saffron City Dojo, talk to its Poke Ball and answer YES)"],
    ["dratini (Celadon Game Corner prize room, a prize for 2800 coins)"] (no
    row: the guide's table lists the prizes top to bottom, and rows are counted
    from 0 only in plans and logs). *)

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

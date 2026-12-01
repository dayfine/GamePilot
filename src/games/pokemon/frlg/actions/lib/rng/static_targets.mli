(** The FireRed static encounters and gifts the [frlg.static_rng] program times,
    by species: where each is, and whether it is a static encounter
    ({!Static_rng}) or a gift ({!Gift_rng}) and how it starts or is received.
    The run option [target] names one.

    GamePilot's own table; the encounters and gifts are pret's (pokefirered
    [data/maps/<map>/scripts.inc]), their presses the fork's. Game Corner prizes
    are left out: they are claimed by row ([prize_row]) in the Dex Collection's
    plans. *)

(** What the static RNG times. *)
type how =
  | Encounter of Static_encounter_presses.trigger
      (** A static overworld encounter, started by its trigger. *)
  | Gift of Gift_dialog.t  (** A gift, received through its dialog. *)

type t = {
  species : string;  (** The species slug, the option's value. *)
  place : string;  (** Where it is, for the player. *)
  how : how;
}
(** One target. *)

val all : t list
(** The birds, Mewtwo, Electrode and Snorlax (encounters); Hitmonchan,
    Hitmonlee, Omanyte, Kabuto, Aerodactyl, Lapras and Eevee (gifts). *)

val default_species : string
(** ["zapdos"], the program's target when the option is not given. *)

val ids : string list
(** Every target's species, in {!all}'s order: the option's values. *)

val find : string -> t option
(** The target of this species. *)

val describe : t -> string
(** ["hitmonchan (Saffron City Dojo, a gift: talk to its Poke Ball and answer
     YES)"]. *)

val encounter_checkpoint : string
(** ["01-static-rng"]: the program's checkpoint for encounters. *)

val gift_checkpoint : string
(** ["02-gift-rng"]: the program's checkpoint for gifts. *)

val encounter_of :
  action:string ->
  string ->
  (t * Static_encounter_presses.trigger, string) result
(** The encounter target of this species and its trigger. [Error] names the
    targets for an unknown species, and for a gift says it is not [action]'s and
    which checkpoint to run. *)

val gift_of : action:string -> string -> (t * Gift_dialog.t, string) result
(** The gift target of this species and its dialog; [Error] as
    {!encounter_of}'s, for an encounter. *)

val encounter_arg :
  options:Run_options.t ->
  where:string ->
  Json_field.obj ->
  (string * Static_encounter_presses.trigger option, string) result
(** An action's ["species"], and with ["species_option"] (a run option's key)
    that option's value when the run gives one, which must be an encounter
    ({!encounter_of} for ["static_rng"]): the species, and its trigger when the
    option named it. *)

val gift_arg :
  options:Run_options.t ->
  where:string ->
  Json_field.obj ->
  (string * Gift_dialog.t option, string) result
(** {!encounter_arg} for a gift ({!gift_of} for ["gift_rng"]): the species, and
    its dialog when the option named it. *)

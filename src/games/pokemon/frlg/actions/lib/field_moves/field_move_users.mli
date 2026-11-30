(** Who in the party uses which field move (Fly, Surf, Strength, ...), by the
    move's slug, as a use of the move found its user. Ported from the fork's
    Programs/AutoStory/PokemonFRLG_AutoStoryFieldMoveUsers.h and .cpp
    ([FieldMoveUsers], [parse_field_move_users()]).

    Where we differ: the users are an immutable value ([record] gives a new
    one), slots count from 1 as GamePilot's do (the fork's from 0; its text form
    counts from 1 too, so the text is the same). *)

type user = {
  slot : int;  (** The party slot, from 1. *)
  species : string;
      (** The species slug of the user, empty when not known (a Fly plan names
          no species). *)
}
(** A field move's user: the fork's [FieldMoveUser]. *)

type t
(** The user of each field move, by the move's slug (["fly"], ["surf"]). *)

val empty : t
(** Nobody known: what the fork's [clear()] leaves, after the party order
    changed (a deposit or a withdrawal). *)

val record : t -> move:string -> slot:int -> species:string -> t
(** [move]'s user is the member in [slot]. *)

val find : t -> string -> user option
(** [move]'s user, if known. *)

val forget : t -> string -> t
(** [move]'s user, no longer known. *)

val to_text : t -> string
(** The users as text, ["fly=3:pidgey,cut=2:"], slots from 1, in move order:
    what is kept on disk ({!Field_move_users_file}), as the fork keeps it in
    AutoStory's settings. *)

type parsed = {
  users : t;
  rejected : string list;
      (** The entries not readable (a slot outside 1-6, a move or species that
          is not a slug, no ["="]), in the text's order: dropped, so their moves
          are found by a party scan. *)
}
(** {!parse}'s result: the fork's [ParsedFieldMoveUsers]. *)

val parse : string -> parsed
(** {!to_text}'s text read back. *)

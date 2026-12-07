(** A move's type, as the type icon beside the move in SV's summary and move
    lists shows it. *)

(** One of the 18 types. *)
type t =
  | Normal  (** Normal. *)
  | Fire  (** Fire. *)
  | Water  (** Water. *)
  | Grass  (** Grass. *)
  | Electric  (** Electric. *)
  | Ice  (** Ice. *)
  | Fighting  (** Fighting. *)
  | Poison  (** Poison. *)
  | Ground  (** Ground. *)
  | Flying  (** Flying. *)
  | Psychic  (** Psychic. *)
  | Bug  (** Bug. *)
  | Rock  (** Rock. *)
  | Ghost  (** Ghost. *)
  | Dragon  (** Dragon. *)
  | Dark  (** Dark. *)
  | Steel  (** Steel. *)
  | Fairy  (** Fairy. *)

val all : t list
(** The 18 types, in the games' own order (Normal first, Fairy last). *)

val name : t -> string
(** The plan's name: the type in lower case (["fire"], ["dark"]). *)

val of_name : string -> t option
(** {!name} read back; [None] for any other word. *)

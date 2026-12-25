(** An Unown's letter: which of the 28 forms its PID makes it. *)

type t
(** A to Z, then ! and ?. *)

val all : t list
(** The 28 letters, in the game's order. *)

val to_string : t -> string
(** ["a"] to ["z"], ["!"] or ["?"], as the encounter slots' slugs end. *)

val of_string : string -> t option
(** The letter {!to_string} writes so; [None] for any other text. *)

val to_text : t -> string
(** {!to_string} in upper case, as the game draws it: for logs. *)

val of_pid : int -> t
(** The game's [GET_UNOWN_LETTER] (pokefirered, include/pokemon.h): the two low
    bits of each PID byte, highest byte first, modulo 28. *)

val species : t -> string
(** The letter's encounter-slot slug: ["unown-c"]. *)

val of_species : string -> t option
(** The letter {!species} names so; [None] for ["unown"] and other species. *)

val of_slots : Wild_encounter.slot array -> t list
(** The letters a chamber's slot table gives, in order, each once; none for a
    table without Unown. *)

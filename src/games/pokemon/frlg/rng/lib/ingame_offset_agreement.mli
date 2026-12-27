(** The in-game offset a location's misses share when each names many: a Pokémon
    met at several advances (an Unown) says only that the offset is one of a
    long list. GamePilot's own. *)

val agreed : used:int -> int list list -> int option
(** The offset the misses point to, each given as the in-game offsets it
    implies. [None], keep [used], unless three misses and two in three name it
    within two advances and it is far likelier than [used], given the usual
    jitter of a landing. A repeat of a miss of several offsets does not count.
*)

(** The box slot of each Unown letter: A in the living dex's own Unown slot (Box
    5 position 27), B to Z in Box 7 positions 5-29, ! and ? in Box 2 at 28 and
    29, from 0 (docs/design/frlg/FRLG-Shiny-Living-Dex.md, section 11).
    GamePilot's own. *)

val unown : string
(** ["unown"]: what the game shows for every letter. *)

val slot : Frlg_rng.Unown_letter.t -> (int * int) option
(** The letter's (box, position). *)

val of_species : string -> (int * int) option
(** {!slot} of ["unown-c"]; [None] for ["unown"] and other species. *)

val letter_at : box:int -> pos:int -> Frlg_rng.Unown_letter.t option
(** The letter whose slot this is. *)

val shown : string -> string
(** The species as the game's screens show it: ["unown"] for ["unown-c"]. *)

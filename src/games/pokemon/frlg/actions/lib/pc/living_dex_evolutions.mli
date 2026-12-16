(** The evolutions the FRLG living dex requirement lists
    (["src/games/pokemon/frlg/assets/shiny_living_dex.json"], decoded in full by
    [Frlg_series.Dex_needs]): each ["evolve"] step's ["from"] and ["into"], so a
    deposit can find the later stages of a species' line. Only the evolutions
    the file lists: a line it does not evolve (Zubat) has none. GamePilot's own.
*)

type t = (string * string) list
(** [(from, into)] species slugs (lower case), in the file's order. *)

val asset : string
(** ["src/games/pokemon/frlg/assets/shiny_living_dex.json"], from the repo root.
*)

val decode : where:string -> Yojson.Safe.t -> (t, string) result
(** Every ["needs"] entry's ["evolve"] steps, in order. *)

val load : unit -> (t, string) result
(** {!decode} of {!asset}. *)

val later_stages : t -> string -> string list
(** The species this one can evolve into, nearest first (Larvitar: Pupitar, then
    Tyranitar; Eevee: its three in the file's order), each once. *)

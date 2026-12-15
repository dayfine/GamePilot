(** frlg.ace's vetted table: the box-name codes and the items each makes, read
    from [src/games/pokemon/frlg/assets/ace_presets.json]
    (docs/design/frlg/FRLG-ACE-Execution.md, "Codes and the vetted table, as
    data"). The names are the literal text typed on the naming screen, so what
    is typed is what was reviewed. New, not in the fork, which has no ACE. *)

type item = {
  slug : string;  (** ["master-ball"]: the run option's value. *)
  id : int;  (** The item's index in the game (pret's [ITEM_*]). *)
  names : string list;  (** The 14 box names, Box 1 first. *)
}
(** One item the table makes. *)

type t = { items : item list  (** In the file's order. *) }
(** The table. *)

val asset : string
(** The table's path from the repo root. *)

val boxes : int
(** 14: every box is named. *)

val parse : Yojson.Safe.t -> (t, string) result
(** The table, or why it is refused. *)

val load : unit -> (t, string) result
(** The table, found from the working directory ({!Repo_io.Repo_files.locate})
    and read once. *)

val slugs : t -> string list
(** Every item's slug, in the file's order. *)

val find : t -> string -> item option
(** The item a slug names. *)

val box_name : item -> int -> string
(** The item's name for box [b] (1 to {!boxes}). *)

val known_names : t -> int -> string list
(** Every name box [b] may hold before or after a run: the game's default
    (["BOX<b>"]) and each item's name for it, each once. *)

val run_item : Run_options.t -> (t * item, string) result
(** The table and the item the run's [item] option names, or why not: no [item]
    option, a slug not in the table, or the table refused. *)

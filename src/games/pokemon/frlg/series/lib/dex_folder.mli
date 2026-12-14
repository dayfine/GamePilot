(** The folder each save's living-dex files are kept in: [dex/] in the local
    FRLG config folder ({!Census_cache.config_env}), one file per save and kind,
    named by the save's {!Census_cache.key} and the kind's suffix ({!Dex_have}'s
    [.have.json], {!Living_dex_file}'s [.living-dex.json],
    {!Living_dex_borrowed}'s [.borrowed.json]). Never in the repo. GamePilot's
    own. *)

val default_dir : unit -> string
(** [<config>/dex]. *)

val of_census_dir : string option -> string option
(** The dex folder for a census folder given in place of the default one
    ([<census dir>/dex], as tests give it); [None] keeps the default. *)

val path : ?dir:string -> Census_cache.save -> suffix:string -> string
(** The save's file of that kind: [<dir>/<save key><suffix>], [dir] by default
    {!default_dir}. *)

(** A passed checkpoint's deposits recorded in the save's living dex file
    ({!Living_dex_file}) when no kept census stands for the boxes before it
    ({!Census_after_pass}): each deposit whose living-dex slot is known fills
    that row, and a borrowed shiny ({!Living_dex_borrowed}) put back in its slot
    leaves the borrowed file. The file is marked stale only for what it cannot
    know: a [living_dex_if_free] deposit while the file is stale (which of its
    slots was free), a withdrawal, or a Day Care move. GamePilot's own. *)

(** Where a deposit went, as the living dex file tells. *)
type placed =
  | Into of Frlg_actions.Living_dex_plan.slot  (** This slot. *)
  | Outside
      (** No living-dex slot: every [living_dex_if_free] choice was held, so the
          PC chose the box. *)
  | Unknown of string  (** Why the file cannot tell. *)

val fill :
  ?trades:(string * string) list ->
  Frlg_actions.Living_dex_plan.slot ->
  species:string ->
  shiny:bool option ->
  Living_dex_file.t ->
  Living_dex_file.t
(** The living dex once a [species] Pokémon was stored in the slot, [shiny] as
    known: filled when it is the slot's own species not known to be plain (a
    borrowed one put back too), waiting for a trade ({!Living_dex_file.waits}),
    else other. A slot outside the living dex changes nothing. *)

val place :
  Frlg_text.Species_names.t ->
  Frlg_actions.Living_dex_evolutions.t ->
  Living_dex_file.t ->
  Frlg_checkpoints.Box_deposits.deposit ->
  placed
(** Where the deposit went: its named slot or its species' living-dex slot; for
    [living_dex_if_free], the first of its choices the file shows empty, known
    only while the file is not stale. *)

val apply :
  ?trades:(string * string) list ->
  Frlg_text.Species_names.t ->
  Frlg_actions.Living_dex_evolutions.t ->
  Frlg_checkpoints.Box_deposits.deposit list ->
  Living_dex_file.t ->
  Living_dex_file.t * string list
(** The file with each deposit, in order, filled in its slot ({!fill}), and the
    reasons of those whose slot is not known. *)

val record :
  ?dir:string ->
  Census_cache.save ->
  id:string ->
  Frlg_checkpoints.Box_deposits.changes ->
  moves:Frlg_checkpoints.Box_deposits.party_move list ->
  (string, string) result
(** Records a pass of checkpoint [id] in the save's living dex file, in [dir]
    (default [<config>/dex]), and gives back its borrowed shinies put back: [Ok]
    what was recorded. Writes nothing when the save has no file. *)

val after_pass :
  ?dir:string ->
  Census_cache.save ->
  id:string ->
  ( Frlg_checkpoints.Box_deposits.changes
    * Frlg_checkpoints.Box_deposits.party_move list,
    string )
  result ->
  unit
(** {!record} of a pass's box changes when the plan says them; else, or when
    recording fails, the file is marked stale. Logs which. *)

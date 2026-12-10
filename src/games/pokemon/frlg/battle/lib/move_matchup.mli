(** Gen 3 move type-effectiveness and STAB scoring for AutoStory battles. Ported
    from the fork's [BattleData] ([type_chart.json], [moves.json],
    [species.json]) for the AutoStory starter and Kanto opponents. *)

val rank_moves :
  Move_powers.t ->
  lead_species:string option ->
  foes:string list ->
  string list ->
  int list
(** Returns damaging move slots (0-based) ordered by expected effective power
    (base power * STAB * mean type effectiveness against [foes]), highest first.
*)

val foes_from_text : string -> string list
(** Extracts known Kanto species slugs mentioned in a battle event's [why] text
    (case-insensitive word match). *)

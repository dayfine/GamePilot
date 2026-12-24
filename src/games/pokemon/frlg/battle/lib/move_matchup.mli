(** Gen 3 move type-effectiveness and STAB scoring for AutoStory battles. Ported
    from the fork's [BattleData] ([type_chart.json], [moves.json],
    [species.json]) for the AutoStory starter and Kanto opponents. *)

val rank_moves :
  ?spa_stage:int ->
  ?acc_stage:int ->
  Move_powers.t ->
  lead_species:string option ->
  foes:string list ->
  string list ->
  int list
(** Returns damaging move slots (0-based) ordered by expected effective power
    (base power * STAB * type effectiveness * accuracy * Gen 3 Sp. Atk stage
    multiplier for Special moves), highest first. *)

val hits_all : Move_powers.t -> foes:string list -> string -> bool
(** Whether the move's type, as the table gives it, affects every one of the
    foes: [tackle] does not affect a Ghost. *)

val foes_from_text : string -> string list
(** Extracts known Kanto species slugs mentioned in a battle event's [why] text
    (case-insensitive word match). *)

(** GamePilot's own: the lead's moves ranked against the foe out
    ({!Trainer_attackers.plan_for_foes}), its name read from the battle screen
    ({!Checkpoint_battles.read_active_foe}) once per foe. *)

val tracked :
  read:(unit -> string option) ->
  still_out:(string -> bool) ->
  rank:(string -> 'a option) ->
  unit ->
  'a option
(** A chooser called each turn: [read] names the foe out and [rank] ranks
    against it; while [still_out] holds for that foe the ranking is kept, so the
    name is read once per foe. A battle's next foe comes out after a faint with
    no prompt when the player has one Pokémon able to fight. *)

val slots_for_foe :
  log:(string -> unit) ->
  string list ->
  Room_policy.member ->
  unit ->
  int list option
(** {!tracked}: the foe read among [candidates] (species slugs), checked each
    turn against its own name only; the lead's move slots ranked against it;
    [None] while no name reads. *)

val with_slots :
  (unit -> int list option) ->
  'pocket Pokemon_battle.Battle.game_steps ->
  'pocket Pokemon_battle.Battle.game_steps
(** [steps] that rank the lead's moves with [choose]. *)

val walk_chooser :
  log:(string -> unit) ->
  options:Run_options.t ->
  Room_policy.member list option ->
  unit ->
  int list option
(** For a trainer met on a walk, whose foes are not known before the battle:
    {!slots_for_foe} among every Kanto species, when the party read has the lead
    in slot 1 and no [battler] option; else [None] every turn. *)

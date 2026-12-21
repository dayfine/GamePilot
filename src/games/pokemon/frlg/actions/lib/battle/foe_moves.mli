(** GamePilot's own: the lead's moves ranked against the foe out
    ({!Trainer_attackers.plan_for_foes}), its name read from the battle screen
    ({!Checkpoint_battles.read_active_foe}) once per foe. *)

val slots_for_foe :
  log:(string -> unit) ->
  string list ->
  Room_policy.member ->
  unit ->
  int list option
(** The lead's move slots ranked against the foe out, read among [candidates]
    (species slugs); [None] when the name does not read. *)

val once_per_foe : (unit -> 'a option) -> (unit -> 'a option) * (unit -> unit)
(** [(read, forget)]: [read] calls [choose] until it gives [Some], then keeps
    that answer until [forget]. *)

val per_foe :
  (unit -> int list option) ->
  'pocket Pokemon_battle.Battle.game_steps ->
  'pocket Pokemon_battle.Battle.game_steps
(** [steps] whose [choose_slots] calls [choose] once per foe, forgotten when the
    game offers a switch or asks for the next member: the turns a new foe comes
    out in the SHIFT battle style, a new game's default. *)

val walk_chooser :
  log:(string -> unit) ->
  options:Run_options.t ->
  Room_policy.member list option ->
  unit ->
  int list option
(** For a trainer met on a walk, whose foes are not known before the battle:
    {!slots_for_foe} among every Kanto species, when the party read has the lead
    in slot 1 and no [battler] option; else [None] every turn. *)

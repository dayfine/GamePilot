(** Whether a program's plans travel by a ride ability only once a Titan has
    given it: a walk by ["dash"] or with ["dash_from_px"]
    ({!Sv_rules.Walk_args.walk_ability}) is refused unless a checkpoint before
    its own, in run order, has a [titan_battle] whose [unlocks] names the
    ability. The plan decoder reads one checkpoint at a time; this check reads
    the whole folder. Not the fork's, whose checkpoints assume the story's
    order. *)

val check : Sv_engine.Plan.t list -> (unit, string) result
(** [plans] in run order. The first walk that names an ability not unlocked
    before its checkpoint is an [Error] naming the checkpoint and event. *)

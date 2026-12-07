(** The story's first catches, in Wild Zone 1, the plan's [catch_tutorial] and
    [battle_then_catch]: ported from PokemonLZA_AutoStoryCatches.cpp, with the
    fork's counts (6 throws, 6 rounds, PokemonLZA_AutoStoryConsoleActions.cpp).
    A wild battle is on while the Run prompt or the alert eye shows
    ({!Look.wild_battle_on}).

    Where it differs: the fork reads [wild_battle_on] from a snapshot after the
    inputs; here from the next read. *)

val catch_tutorial : Steps.game_steps -> max_throws:int -> Steps.outcome
(** Throws until a tutorial card shows in the lines after one (caught); a throw
    that breaks out into a wild battle (not the last) weakens the target and
    passes the lines before the next. [no_catch] after [max_throws]. *)

val battle_then_catch : Steps.game_steps -> max_rounds:int -> Steps.outcome
(** Rounds of weakening the target, then a throw, each with its lines passed. A
    round after the first in which no attack landed: with no wild battle on,
    caught; else the camera sweeps right ({!Lock_on_sweep}) for the target.
    [still_a_target] after [max_rounds]. *)

(** {1 Shared with the zone catches} *)

val story_throw : Ball_throw.options
(** ZL 500 ms, ZL and ZR 1.5 s, then 8 s for the ball. *)

val lines : Steps.game_steps -> Press_through_lines.passed
(** The lines after a throw or a battle, passed with A (quiet 3 s, 30 s at
    most). *)

val wild_battle_on : Steps.game_steps -> bool
(** On the next read, the Run prompt or the alert eye. *)

val weaken_target : Steps.game_steps -> int
(** Attacks until 3 land (12 tries at most): the attacks that landed. *)

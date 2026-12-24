(** AutoStory's Pokemon League actions: ["league_top_up"] (between-fight lead HP
    and PP recovery) and ["hall_of_fame"] (post-Champion Oak talk, Hall of Fame
    recording, credits, and continuing the Hall of Fame save into Pallet Town).
    Ported from the fork's AutoStory/PokemonFRLG_AutoStoryHallOfFame.cpp and
    AutoStory/PokemonFRLG_AutoStoryLeaguePlan.cpp ([frlg/lean]). *)

val league_top_up : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** Tops up the lead Pokemon before a League fight (skips Lorelei who starts
    healed at Indigo Plateau, uses a Full Restore before Bruno/Agatha/Lance, and
    also uses an Elixir before the Champion). *)

val status_of_party :
  Frlg_readers.Party_health.status option -> Battle_policy.Turn_policy.status
(** The lead's status as the top-up plans for it. The party menu shows that
    there is a status, not which, so it is one that only a Full Heal is sure to
    cure. *)

val hall_of_fame : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** Advances through the post-Champion Rival/Oak dialog, Hall of Fame recording,
    save, and credits until the Load menu appears, then loads the Hall of Fame
    save. *)

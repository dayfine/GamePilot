(** AutoStory's [pc] game action: deposits or withdraws a party/box slot at a
    Pokémon Center PC, ported from the fork's [PokemonFRLG_AutoStoryPcStorage].
    Supports [do] (["deposit"] or ["withdraw"]), [slot] (1-based), optional
    [box] (1-based, default 1), and optional [if_present] (skip when the party
    has fewer than [slot] members). *)

val handlers :
  log:(string -> unit) ->
  party:Party_roster.t ref ->
  (string * Pokemon_engine.Game.game_action) list
(** Registers ["pc"]. *)

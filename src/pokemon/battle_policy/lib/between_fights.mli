(** Pure between-fight top-up planner and entry-contract checker for multi-fight
    gauntlets (Pokémon League). Ported from the fork's
    [PokemonFRLG_AutoStoryPlannedBetween.h] and
    [StoryData/frlg-league-plan.json] ([planned_between], [contract.entry]). *)

type carry = {
  hp : int;
  max_hp : int;
  status : Turn_policy.status;
  bag : (string * int) list;
}
(** Lead's HP, status, and bag counts between two fights. *)

val plan :
  ?need_elixir:bool -> reserve:(string * int) list -> carry -> string list
(** Computes the ordered list of items to apply to the lead before the next
    fight, holding every item count at or above [reserve]. *)

val check_contract :
  bag:(string * int) list ->
  contract:(string * int) list ->
  (unit, string list) result
(** Verifies every [(slug, min_qty)] in [contract] is met in [bag]. Returns
    [Error shortages] listing every ["<slug> <have>/<need>"] shortfall. *)

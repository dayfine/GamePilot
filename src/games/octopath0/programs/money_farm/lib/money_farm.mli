(** Octopath Traveler 0's money farm: on the ship, heal the party; land, let the
    octopus pay, escape and walk back; until enough rounds have paid. A battle
    that {!Reset_rule} gives up is followed by a reset. It decides only;
    {!game_steps} reads and plays the game. GamePilot's own. *)

type goal = {
  paid_rounds : int;  (** The rounds that must pay and end on the ship. *)
  money : int option;  (** Stop once this much is earned, too. *)
}
(** When the farm stops. *)

type progress = {
  paid : int;  (** Rounds that paid and ended on the ship. *)
  resets : Reset_rule.reason list;
      (** Why each round that ended in a reset did, the latest first. *)
  items_used : int;  (** Items from the bag, the first rest's included. *)
  earned : int;  (** Money now less money at the start. *)
}
(** What a run has done so far. *)

type game_steps = {
  rest : unit -> (Octopath0_actions.Ship_healing.result, string) result;
      (** Heals the party in the ship's menu and closes it. *)
  find_battle : unit -> (unit, string) result;
      (** From the ship into the octopus. *)
  fight : unit -> (Octopus_battle.t, string) result;
      (** Plays the battle until the party is out or gives it up. *)
  return_to_ship : unit -> (unit, string) result;
      (** From the end of the battle to the ship, where the game saves. *)
  reset : unit -> (unit, string) result;
      (** Restarts the game from its last save, on the ship. *)
  log : string -> unit;  (** One line of the run's log. *)
  show : goal -> progress -> unit;
      (** Shows the counters, at the start and after each round. *)
}
(** What the farm reads and does in the game. *)

type failure = {
  why : string;  (** The step that failed. *)
  so_far : progress;  (** Up to then. *)
}
(** Why a run stopped before its goal. *)

val most_resets_in_a_row : int
(** This many resets with no paid round between them stop the run. *)

val run : game_steps -> goal -> (progress, failure) result
(** Rests, then plays rounds until the goal is met, resting after each and
    logging one line for it. A walk or a battle that fails costs its round and a
    reset. A rest or a reset that fails stops the run, and so does a party that
    is not fit for another round. *)

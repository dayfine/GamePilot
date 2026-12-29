(** Octopath Traveler 0's money farm: rest when needed, find a battle, fight it,
    read the money, until the goal is met. It decides only; {!game_steps} reads
    and plays the game. It never saves. GamePilot's own. *)

type goal = {
  rounds : int;  (** the most battles to fight *)
  money : int option;  (** stop once this much is earned *)
}
(** When the farm stops. *)

(** How a battle ended. *)
type battle_end =
  | Won  (** the battle was won *)
  | Escaped  (** the party ran away; it counts as a round *)
  | Party_fell  (** the whole party fell: the farm stops *)

type game_steps = {
  read_money : unit -> (int, string) result;  (** the money held now *)
  needs_rest : unit -> (bool, string) result;
      (** whether the party is too weak for another battle *)
  rest : unit -> (unit, string) result;
      (** recover and come back to the farming spot *)
  find_battle : unit -> (unit, string) result;  (** walk until one starts *)
  fight : unit -> (battle_end, string) result;
      (** play the battle until the party is back on the field *)
  log : string -> unit;
}
(** What the farm reads and does in the game. *)

type progress = {
  fought : int;  (** battles fought *)
  won : int;  (** battles won *)
  earned : int;  (** money now less money at the start *)
}
(** What a run has done so far. *)

type failure = {
  why : string;  (** the step that failed, or that the party fell *)
  so_far : progress;  (** up to the last finished round *)
}
(** Why a run stopped before its goal. *)

val run : game_steps -> goal -> (progress, failure) result
(** Farm until [goal.rounds] battles are fought or [goal.money] is earned. The
    first step that fails stops the run. *)

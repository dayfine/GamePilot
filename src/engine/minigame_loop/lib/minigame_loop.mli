(** One loop for playing a minigame on the console: look, observe, score the
    last move, decide, act, log, until the game ends it, the minigame says it is
    done, or a step cap. A minigame gives what it sees and how it chooses
    ({!MINIGAME}); a game gives its looks and presses ({!Make.game_steps}), so
    the same minigame runs on the console or on a simulator of its board. Names
    no game. GamePilot's own, from docs/design/Minigame-Loop.md (section 4). *)

type progress = {
  done_ : int;  (** how much of the goal is met: items dug out, Wooloo home *)
  total : int;  (** the whole goal *)
  budget_left : int option;
      (** what is left to spend (wall integrity, a timer), if the minigame has a
          budget *)
}
(** How far a minigame is toward its goal, from one look. *)

(** What a move is for. *)
type mode =
  | Act  (** a target is in view: work on it *)
  | Search  (** goal not met and nothing in view: look where not looked yet *)
  | Recover  (** a stall, or a screen that is not the play field *)

(** What the minigame chose after a look. *)
type 'action decision =
  | Move of mode * 'action  (** make this move *)
  | Done  (** the goal is met: stop without acting *)

(** What one look shows. *)
type 'observation sighting =
  | Playing of 'observation  (** the minigame's screen, read *)
  | Ended of string
      (** the game ended the minigame (a closing dialog, the screen left); the
          string says what was seen and is logged *)

(** One input of a move, in the order it is sent. *)
type 'press input =
  | Press of 'press  (** one press, in the minigame's own words *)
  | Wait_ms of int  (** wait this long, as an animation plays out *)

(** What a minigame gives the loop. *)
module type MINIGAME = sig
  type look
  (** What the game's eyes give for one frame. *)

  type observation
  (** What the minigame makes of one look. *)

  type memory
  (** What the minigame keeps between looks. *)

  type action
  (** One move. *)

  type press
  (** One press of the minigame's controls. *)

  val observe : memory -> step:int -> look -> observation sighting
  (** Reads one look at step [step] (0 for the first). *)

  val progress : memory -> observation -> progress
  (** How far toward the goal this observation is. *)

  val decide : memory -> stalled:bool -> observation -> action decision
  (** The next move: pure. [stalled]: the loop counted the stall limit of moves
      in a row with no progress. *)

  val notes : memory -> step:int -> observation -> action -> string list
  (** Log lines for the move, logged before it is made. *)

  val inputs : memory -> observation -> action -> press input list
  (** The presses and waits that make the move. *)

  val remember : memory -> observation -> action -> memory
  (** The memory after the move. *)
end

(** The loop over one minigame. *)
module Make (M : MINIGAME) : sig
  type game_steps = {
    look : unit -> (M.look, string) result;
        (** the next frame's look; [Error] fails the run (a frame timed out) *)
    act : M.press -> unit;  (** sends one press *)
    wait : int -> unit;  (** waits so many ms *)
    now : unit -> float;  (** the clock, in ms *)
    log : string -> unit;  (** writes one log line *)
  }
  (** What the loop needs of a game, on the console or on a simulator. *)

  (** Why a run stopped. *)
  type ending =
    | Game_ended of string  (** {!M.observe} saw the game end it *)
    | Goal_met  (** {!M.decide} said [Done] *)
    | Step_cap  (** [max_steps] moves were made *)

  type outcome = {
    steps : int;  (** moves made *)
    ending : ending;  (** why it stopped *)
    memory : M.memory;  (** the minigame's memory at the end *)
    progress : progress option;  (** the last progress read, if any *)
    stalls : int;  (** how many times the stall limit was reached *)
    elapsed_ms : float;  (** from the start of the run to its end *)
    slowest_step_ms : float;  (** the longest one look-to-move step took *)
  }
  (** How a run went. *)

  val run :
    ?stall_after:int ->
    max_steps:int ->
    game_steps ->
    M.memory ->
    (outcome, string) result
  (** Plays from [memory] until the game ends the minigame, [decide] says
      [Done], or [max_steps] moves are made. A move scores a miss when the
      progress read after it is no higher than before; [stall_after] misses in a
      row pass [stalled] to the next [decide], then the count starts again. With
      no [stall_after], [stalled] is always [false]. [Error] is the first failed
      look's. *)
end

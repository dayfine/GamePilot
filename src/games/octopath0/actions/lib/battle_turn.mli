(** One member's turn in a battle: the hand is moved to a row and read there
    before anything is confirmed. Lists open on their last used row, or straight
    inside the last used skill list, so no row is counted from the top. *)

type game_steps = Octopath0_readers.Battle_screen.t Game_screen.game_steps
(** The battle's screen, read and pressed. *)

(** Who a skill is for. *)
type target =
  | Marked_target
      (** The one the game marks by itself: the only enemy, or the member. *)
  | Ally of Octopath0_readers.Party_member.place  (** This party member. *)

(** How much BP a skill takes. *)
type boost =
  | No_boost  (** None. *)
  | As_far_as_it_goes  (** R three times, whatever BP there is. *)
  | Only_at_max  (** R three times; not used unless that reaches MAX. *)

type skill = {
  name : string;  (** Its name, for the log. *)
  list : Octopath0_readers.Battle_cursor.command;
      (** The command that opens the list it is in. *)
  row : int;  (** Its row in that list, 0 at the top. *)
  boost : boost;  (** The BP it takes. *)
  target : target;  (** Who it is for. *)
}
(** A skill and how it is used. *)

(** What came of trying a skill. *)
type use =
  | Used  (** Its target was confirmed. *)
  | Not_usable of string
      (** The game refused it, or its boost fell short; the member's turn is
          still open. *)

val list_open : Octopath0_readers.Battle_screen.t -> bool
(** A member's turn is open: a list with the hand on it, and an acting row. *)

val choose :
  game_steps -> Octopath0_readers.Battle_cursor.command -> (unit, string) result
(** Goes back to the main list (B leaves a skill list or a target), moves to the
    command and presses A. *)

val bring_reserve : game_steps -> (unit, string) result
(** Goes back to the main list and presses ZR: the acting member and their back
    partner change places, and the turn becomes the partner's. *)

val use_skill : game_steps -> skill -> (use, string) result
(** Opens the skill's list, moves to it, boosts, picks the target and confirms.
*)

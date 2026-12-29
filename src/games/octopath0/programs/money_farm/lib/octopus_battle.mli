(** The battle with the octopus, from its first turn until the party is out or
    {!Reset_rule} gives it up. Each turn is read afresh: who acts, which list is
    open and who is down, so a lost press or a member swapped by the game only
    costs another look. *)

(** How a battle ended. *)
type ending =
  | Paid  (** The money was taken and the party escaped. *)
  | Given_up of Reset_rule.reason  (** The game must be reset. *)

type t = {
  ending : ending;  (** How it ended. *)
  fallen : int;  (** The members down when it ended, front and back. *)
}
(** One battle's result. *)

val fight :
  party:Farm_party.t ->
  Octopath0_actions.Battle_turn.game_steps ->
  (t, string) result
(** Plays the battle. An error when no turn opens, or the battle outlasts its
    most moves. *)

(** What the battle lets a catch do this turn, from two facts about the foe read
    anew at every action menu: its HP (high or low against the policy's
    threshold) and its status. Balls, heals and switches are always allowed; a
    status move only on a foe with no status; a chip or setup move only while
    its HP is high and no status hurts it each turn (poison, burn: no HP floor
    holds); a move the policy has no role for never (it can knock out a foe at 1
    HP). GamePilot's own: the fork has no catch policy. *)

(** The foe's HP against the policy's threshold. *)
type foe_hp =
  | High
      (** Above [foe_hp_target] (before the first ball) or [foe_hp_rechip]. *)
  | Low  (** At or below it, or unread. *)

(** Whether the foe shows a major status. *)
type foe_status =
  | No_status  (** The foe reads healthy. *)
  | Statused  (** Asleep or paralysed, or unread. *)
  | Hurt_each_turn
      (** Poisoned or burned: {!Pokemon_catch.Catch_state.Other_status}, which
          FRLG's reader also gives for freeze; a frozen foe is treated the same
          (balls, no chip), as no catch freezes on purpose. *)

type t = { hp : foe_hp; status : foe_status }
(** The two facts a turn's choices depend on. *)

val describe : t -> string
(** E.g. ["foe HP low, statused"], for logs and tests. *)

val hp_threshold : Catch_state.policy -> Catch_state.t -> float
(** The foe HP ratio above which its HP is {!High}: [foe_hp_target] before the
    first ball, [foe_hp_rechip] after. *)

val of_state : Catch_state.policy -> Catch_state.t -> t
(** The foe's HP and status as observed. *)

val allows :
  Catch_state.policy -> Catch_state.t -> t -> Catch_state.command -> bool
(** Whether the command is allowed for the foe's HP and status, as above. *)

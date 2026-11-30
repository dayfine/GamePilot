(** What the battle lets a catch do this turn, read from two facts about the foe
    taken apart: its HP (high or low against the policy's threshold) and its
    status (none or statused).

    Neither fact implies an order: the plan may status a foe at full HP first
    (Thunder Wave, then False Swipe) or chip first, and a foe that heals or
    loses its status moves back. Both are read again at every action menu, so a
    catcher restarted mid-battle reads the same as one that saw it all.

    Balls, heals (items, or the wall's heal move) and switches are always
    allowed. A status move only on a foe with no status (on a statused one it
    wastes a turn). A chip move (False Swipe, the heavy chipper's attack) or a
    setup move only while the foe's HP is high: once it is low no move that
    deals damage, False Swipe included, which there only wastes turns. So:
    - high, no status: status, chip, setup, heals, switches, balls;
    - high, statused: chip, setup, heals, switches, balls;
    - low, no status: status, heals, switches, balls;
    - low, statused: heals, switches, balls.

    A move the policy has no role for (Electrode's Discharge) is never allowed.
    Console A, 2026-11-29: a paralysed Latios at 1 HP was knocked out by a
    Discharge. *)

(** The foe's HP against the policy's threshold. *)
type foe_hp =
  | High
      (** Above [foe_hp_target] (before the first ball) or [foe_hp_rechip]. *)
  | Low  (** At or below it, or unread. *)

(** Whether the foe shows a major status. *)
type foe_status =
  | No_status  (** The foe reads healthy. *)
  | Statused  (** Asleep, paralysed or another status, or unread. *)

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

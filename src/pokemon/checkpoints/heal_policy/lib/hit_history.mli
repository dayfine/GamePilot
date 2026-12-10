(** The lead's turns in a battle as {!Heal_guard} reads them: what it did, the
    HP it lost to the foe's last hit, and what each healing rule's medicine
    healed, measured from the lead's HP at consecutive action menus. A heal
    measured at 0 or less is no measurement: the rule keeps its last heal over
    0, or has none. Pure and game-agnostic; GamePilot's own (the fork reads hits
    from move data). *)

type t
(** The turns so far, since the lead came in. *)

(** What the lead did at an action menu. *)
type action =
  | Heal of int  (** rule [i]'s medicine was used *)
  | Attack  (** a move was chosen *)

val start : t
(** No turn yet, no HP read. *)

val acted : t -> action -> t
(** The lead did [action] this turn; measured at the next {!menu}. *)

val menu : t -> hp:float option -> t
(** An action menu, with the lead's HP when read: the turn acted on since the
    last menu is measured and kept. A menu with no action since the last (a move
    refused, an item not used) is the same turn: nothing is measured. An unread
    HP measures nothing, and the next turn is not measured from an older read.
*)

val lead_changed : t -> t
(** Another battler is out (sent in, switched): {!start} again, its hits and
    heals belonged to the battler that was out. *)

val view : t -> rule:int -> hp:float -> max_hp:float -> Heal_guard.view
(** What {!Heal_guard.decide} reads for rule [rule]'s heal now. *)

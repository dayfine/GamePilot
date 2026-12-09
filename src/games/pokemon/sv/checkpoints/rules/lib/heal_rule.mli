(** One reactive healing rule of an SV trainer battle: which Medicine row of the
    in-battle Bag to use on the lead, when, and how often. GamePilot's own: the
    fork's battles never heal. *)

(** What makes a rule heal. *)
type trigger =
  | Poisoned
      (** A plan's ["poisoned"]: the lead's card in battle shows the poison
          badge. *)
  | Hp_yellow
      (** A plan's ["hp_yellow"]: the lead's HP bar in battle is not green
          (yellow, orange or red). *)
  | Hp_below
      (** A plan's ["hp_below"]: the lead's HP bar is lit less than the rule's
          [hp_below] percent. *)

type t = {
  row : int;
      (** The item's row in the Medicine pocket at the battle's start, from 0 at
          the top. *)
  trigger : trigger;  (** when the rule heals *)
  max_uses : int;  (** the most this rule heals in one battle *)
  stock : int option;
      (** A plan's ["stock"]: how many of the item the Bag holds at the battle's
          start. Once that many are used the row is gone and the rows below it
          move up one; [None]: the item never runs out here. *)
  hp_below : int option;
      (** A plan's ["hp_below"] percent: the rule heals only while the lead's HP
          bar is lit less than this (required for [Hp_below], optional for the
          others: a poison cure held back while HP is high). *)
}
(** A healing rule. A battle checks its rules in plan order at each action menu
    and uses the first whose trigger holds and that has uses left. *)

val trigger_name : trigger -> string
(** ["poisoned"], ["hp_yellow"] or ["hp_below"], as a plan writes it. *)

val trigger_of_name : string -> trigger option
(** {!trigger_name} read back. *)

val of_max_uses : int -> t list
(** A plan's older ["heal_max_uses": n]:
    [[{row 0; Hp_yellow; n; no stock; no hp_below}]], or no rule when [n] is 0.
*)

val to_string : t -> string
(** ["row 2 when poisoned (HP under 60%) x2 (stock 3)"]; the HP and stock parts
    only when given. *)

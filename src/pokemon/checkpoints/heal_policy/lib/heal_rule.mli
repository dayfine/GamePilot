(** One reactive healing rule of a battle: which item to use on the battler out,
    when, and how often. Game-agnostic: a game reads the triggers its own way (a
    status badge, the HP bar's colour or fill) and finds the item by [row].
    GamePilot's own: the fork's battles never heal.

    Today SV's trainer battles heal by these rules. BDSP's Medicine pocket rows,
    FRLG's party HP and status reads and {!Pokemon_battle.Battle.item}'s pocket
    row are the same shape. *)

(** What makes a rule heal. *)
type trigger =
  | Poisoned
      (** A plan's ["poisoned"]: the battler's status shows poison (a status
          condition). *)
  | Hp_yellow
      (** A plan's ["hp_yellow"]: the battler's HP bar is not green (yellow,
          orange or red): HP in a colour band. *)
  | Hp_below
      (** A plan's ["hp_below"]: the battler's HP bar is lit less than the
          rule's [hp_below] percent. *)

type t = {
  row : int;
      (** The item's row, from 0 at the top, in the bag pocket the game heals
          from (SV, BDSP: Medicine), as it stands at the battle's start. *)
  trigger : trigger;  (** when the rule heals *)
  max_uses : int;  (** the most this rule heals in one battle *)
  stock : int option;
      (** A plan's ["stock"]: how many of the item the bag holds at the battle's
          start. Once that many are used the row is gone and the rows below it
          move up one; [None]: the item never runs out here. *)
  hp_below : int option;
      (** A plan's ["hp_below"] percent: the rule heals only while the HP bar is
          lit less than this (required for [Hp_below], optional for the others:
          a poison cure held back while HP is high). *)
}
(** A healing rule. A battle checks its rules in plan order at each action menu
    and uses the first whose trigger holds and that has uses left
    ({!Heal_tally.pick}). *)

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

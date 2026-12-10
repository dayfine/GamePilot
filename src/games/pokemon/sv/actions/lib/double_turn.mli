(** Whose action menu is up in an SV double battle: the left battler's (the left
    card, which the HP probes read, and the Bag's first party row) or its
    partner's. The partner's menu follows the left battler's choice at once;
    after the partner (or a lone battler, taken for the left) the turn plays.
    GamePilot's own; the fork's doubles (PokemonSV_WorldNavigation.cpp) only
    mash A. *)

type t
(** The battle's turn so far. *)

(** The two action menus of a double. *)
type position =
  | Left  (** The left battler's menu. *)
  | Partner  (** Its partner's menu. *)

val create : unit -> t
(** The left battler's menu comes first. *)

val position : t -> position
(** Whose menu is up. *)

val acted : t -> menu_followed:bool -> unit
(** The battler at the menu chose (a move, an item used): the partner's menu is
    next when the left battler chose and an action menu showed right after
    ([menu_followed]); the left battler's otherwise. *)

val acted_then_watch : t -> unit
(** {!acted}, an action menu watched for {!menu_follow_ms} after the choice. *)

val menu_follow_ms : int
(** 3 200: how long after a choice a menu counts as the partner's. A move's
    refusal check ({!Battle_steps}) waits this long too. *)

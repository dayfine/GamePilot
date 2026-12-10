(** Whose action menu is up in an SV double battle: the left battler's (position
    0: the left card, which the HP probes read, and the Bag's first party row)
    or its partner's (1). The partner's menu follows the left battler's choice
    at once; after the partner (or a lone battler, taken for the left) the turn
    plays. GamePilot's own: the fork's doubles mash A
    ([run_trainer_double_battle_press_A], PokemonSV_WorldNavigation.cpp). *)

type t
(** The battle's turn so far. *)

val create : unit -> t
(** The left battler's menu comes first. *)

val position : t -> int
(** 0 at the left battler's menu, 1 at its partner's. *)

val acted : t -> menu_followed:bool -> unit
(** The battler at the menu chose (a move, an item used): the partner's menu is
    next when the left battler chose and an action menu showed right after
    ([menu_followed]); the left battler's otherwise. *)

val acted_then_watch : t -> unit
(** {!acted}, an action menu watched for {!menu_follow_ms} after the choice. *)

val menu_follow_ms : int
(** 3 200: how long after a choice a menu counts as the partner's (the move
    check's wait, {!Battle_steps}). *)

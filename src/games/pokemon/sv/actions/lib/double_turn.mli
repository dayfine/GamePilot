(** Whose action menu is up in an SV double battle: the left battler's (position
    0: the left card, which the HP probes read, and the first row of the Bag's
    party column) or its partner's (position 1). The game asks the left battler
    first each turn; once it has chosen, the partner's action menu follows at
    once, while after the partner (or a battler alone) the turn plays out. A
    partner left alone (the left side fainted, no one to send in) is taken for
    the left battler.

    GamePilot's own: the fork's double battles mash A
    ([run_trainer_double_battle_press_A] in PokemonSV_WorldNavigation.cpp) and
    never ask whose turn it is. A double's frames show both cards at every menu,
    the chooser's outlined, the left card first. *)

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

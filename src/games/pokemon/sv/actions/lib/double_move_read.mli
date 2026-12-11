(** What a double battle's screen shows around a move's choice
    ({!Battle_steps}): an action menu with its cursor on Battle reads as the
    move menu on slot 1, so a move menu counts only with its PP digits showing
    ({!Sv_readers.Battle_move_menu.shown_with_pp}). GamePilot's own. *)

val menu_gone : unit -> unit option
(** [Some ()] once the latest frame shows no move menu. *)

val after_choice : int -> unit -> [ `Move | `Action ] option
(** After the move in a slot was chosen: [`Move], the move menu still on that
    slot (a refusal); [`Action], an action menu (the partner's); [None] for
    anything else, a move menu on another slot sliding away among them. *)

val refusal_holds : int -> bool
(** {!after_choice} still [`Move] after a settle: a refusal, not a menu on its
    way out. *)

(** {!Menu_control}'s game steps on a live Sword and Shield game: the X menu,
    the Save screen and the Y-Comm icon read from a fresh frame, inputs sent
    through the effects. *)

val read_screen : unit -> Menu_control.screen
(** The menu, Save screen and Y-Comm icon on a fresh frame; none shown when
    there is no frame. *)

val game_steps : log:(string -> unit) -> Menu_control.game_steps
(** {!read_screen}, the effects' submit and clock, and [log]. *)

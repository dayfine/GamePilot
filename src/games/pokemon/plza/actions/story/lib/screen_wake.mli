(** Wakes a dimmed screen before anything is read from it ({!Switch.Stick_wake}:
    the right stick up, then down, then 500 ms). Ours: the fork runs its
    programs with the console awake. A dimmed frame reads as nothing, so a
    resume check would miss a dialog. The right stick does nothing in a
    dialogue, a menu or a battle's HUD, unlike a button (B backs out of the new
    game's menus); up then down keeps the camera's heading, so the walk legs
    after it keep their aim. *)

val run : Steps.game_steps -> unit
(** The stick up, down and the wait, as above. *)

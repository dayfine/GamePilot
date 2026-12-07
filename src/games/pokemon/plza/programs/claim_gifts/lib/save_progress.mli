(** Saving from the main menu with Save Progress, checked by the SAVE dialog's
    "Last Saved" time ({!Plza_readers.Save_dialog}): the dialog is reopened
    until its current time reads another minute, then the game saves, and the
    save counts only when "Last Saved" changed. Waiting for the minute makes the
    save's minute differ from any save before it, so every save waits up to a
    minute. Ours: the fork's PLZA programs do not save from this dialog. The
    probes must be subscribed ({!Mystery_gift.probes}). *)

val save : log:(string -> unit) -> (unit, string) result
(** Saved as above, back on the overworld. [Error] when the dialog or the menu
    does not show, the current time has not changed after 6 reopens (no A
    pressed), or "Last Saved" did not change. *)

(** Out of the Safari Zone early, back to its gate in Fuchsia City: START,
    RETIRE (found by its name), YES to "Would you like to retire?", then B
    through the attendant's lines until the overworld shows. FireRed cannot save
    inside the Safari Zone (its Start menu has no SAVE), so a catch there leaves
    by this before the plan saves. GamePilot's own: the fork's Safari programs
    reset after a catch instead of walking out (pokefirered
    [SafariZone_EventScript_Retire]). *)

val retire : log:(string -> unit) -> unit -> unit
(** Raises {!Menu_input.Action_failed}: [no_start_menu], [retire_not_on_menu]
    (not in the Safari Zone), [retire_no_question] or [not_closed]. *)

val handlers :
  log:(string -> unit) -> (string * Pokemon_engine.Game.game_action) list
(** [safari_retire], no args. *)

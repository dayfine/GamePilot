(** The flags a plan's [skip_if] names, read from the screen when the event
    comes up, as PLZA's [Resume_flags]: ["no_talk_shows"] (the overworld with no
    dialog box: no talk, scene or battle is up), for a talk's events after a
    walk's ["end": "dialog_if_any"] that a save past the scene no longer shows.
    GamePilot's own: the fork's segments run on a save at their start. *)

val no_talk_shows : string
(** ["no_talk_shows"]. *)

val known : string -> (unit, string) result
(** The flag is one of the above; else why not. *)

val check : Sv_engine.Plan.t list -> (unit, string) result
(** Every [skip_if] flag of the plans' events is {!known}; else the first
    checkpoint, event and why. Checked when the plans load. *)

val holds : Sv_walk.Walk_and_talk_steps.screen -> string -> bool
(** The flag holds on that screen; an unknown flag does not. *)

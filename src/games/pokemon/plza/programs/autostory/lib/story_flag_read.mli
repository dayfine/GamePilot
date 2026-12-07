(** The story flags a checkpoint promises at its end that PLZA can read
    ({!Plza_rules.readable_flags}), read from the game for the runner's end
    check and its "already at its end" pre-pass ({!Engine_run.Runner}). Ours:
    the fork checks no end.

    [mystery_gift] holds when the main menu's sixth row, Link Play, shows: it
    appears with Mystery Gift once Mable's research reward is claimed. *)

val read :
  Plza_story.Steps.game_steps ->
  checkpoint_id:string ->
  string list ->
  (string * bool) list
(** Each flag read, set or clear; a flag that could not be read (no menu, or the
    menu not closed again) or that PLZA does not read is left out, so its
    promise is not checked. *)

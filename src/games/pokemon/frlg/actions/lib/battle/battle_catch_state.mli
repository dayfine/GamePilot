(** What the FRLG catch reads off {!Frlg_readers.Battle_hud} at the action menu:
    the {!Pokemon_catch.Catch_state.t} its policy decides on, and the log line
    saying what was read. Used by {!Battle_catch_steps}. GamePilot's own module
    (not in the fork). *)

val of_frame :
  turn:int ->
  active_slot:int ->
  balls_thrown:int ->
  medicines_left:(string * int) list ->
  Effects.measurements option ->
  Pokemon_catch.Catch_state.t
(** The state at the action menu: both HP bars and statuses as the HUD reads
    them on the frame ([None]: unread), with the tracker's turn, active slot,
    balls thrown and medicines left. *)

val describe : Pokemon_catch.Catch_state.t -> string
(** The log line for a state: the foe's HP and status, and ours. *)

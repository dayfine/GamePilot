(** The walk's view of a live Sword and Shield screen: what a frame shows a walk
    (overworld, a screen endpoint, a battle), and stick holds raced against the
    motion flow and, when asked, against the screen leaving the overworld. *)

val classify_walk : Effects.measurements -> Swsh_actions.Screen_walk.observation
(** What a frame shows a walk: the battle menu, a black or white fade, a
    dialog, or the overworld. *)

val read_walk_screen : unit -> Swsh_actions.Screen_walk.screen
(** {!classify_walk} on a fresh frame. *)

val race_with_grace :
  grace_ms:float ->
  Wire.command ->
  stop:(Swsh_actions.Screen_walk.motion_frame -> bool) ->
  until_screen:bool ->
  Swsh_actions.Screen_walk.race_outcome
(** Run one stick hold, stopping when [stop] says so or, when [until_screen],
    on a frame off the overworld at least [grace_ms] into the hold. *)

val race_one :
  Wire.command ->
  stop:(Swsh_actions.Screen_walk.motion_frame -> bool) ->
  until_screen:bool ->
  Swsh_actions.Screen_walk.race_outcome
(** {!race_with_grace} past the X menu's fade-out: every walk opens and closes
    the menu to confirm control, and its bright fade-out reads as a white fade
    as the hold starts. *)

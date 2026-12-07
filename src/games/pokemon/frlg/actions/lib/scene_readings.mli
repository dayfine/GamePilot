(** The core settle loop ({!Screen_state.Settle}) fed by FireRed's readers: a
    look is {!Frlg_readers.Screen_facts} on the latest frame, plus free control
    (no fade, box, battle or Start menu) and a still screen, which one frame
    can't give. The fork has no FireRed reader for either. Text is pressed
    through with B, as the fork's AutoStory does: B never starts a talk and
    never answers yes. Unlike the fork, which mashes B through a fade-in
    (Programs/AutoStory/PokemonFRLG_AutoStoryActions.cpp), a settle that awaits
    fade-ins sends nothing until the fade-in is over. *)

val probes : Wire.probe_spec list
(** What the looks read: {!Frlg_readers.Screen_facts.probes} and the Start
    menu's. *)

val max_still_change : float
(** The sum of the three channels' mean change over the middle of the screen
    below which it counts as still: 3. *)

val game_steps :
  ?menu_open:(Effects.measurements -> bool) ->
  ?arrived:(Effects.measurements -> bool) ->
  ?await_fade_in:bool ->
  flee_battle:(unit -> bool) ->
  log:(string -> unit) ->
  unit ->
  Screen_state.Settle.game_steps
(** A fresh settle's looks and presses, keeping its own last look. [menu_open]
    (a menu with no box or fade: the party, a summary) is no free control;
    [arrived] (its probes the caller's) is the arrival read; with
    [await_fade_in], a fade-in still coming up is no free control and gets no B.
*)

val settle :
  ?menu_open:(Effects.measurements -> bool) ->
  ?arrived:(Effects.measurements -> bool) ->
  ?await_fade_in:bool ->
  ?start:Wire.command list ->
  Screen_state.Settle.kind ->
  label:string ->
  battle_ends:bool ->
  log:(string -> unit) ->
  (unit, Pokemon_engine.Failure.cause) result
(** Runs the settle of that kind with {!probes} subscribed, fleeing no battle;
    [start] presses (the item's USE) run with every frame watched, so a warp in
    them counts. [Ok] once quiet, or at a battle if [battle_ends]; else a battle
    fails as [battle], the cap as [not_settled]. *)

val until_battle :
  label:string ->
  log:(string -> unit) ->
  (unit, Pokemon_engine.Failure.cause) result
(** The talk settle through a scene's text until a battle starts: a trainer's
    next battle, after the lines between two of them. Fails as [no_battle] when
    the overworld goes quiet first, and as [not_settled] at the cap. *)

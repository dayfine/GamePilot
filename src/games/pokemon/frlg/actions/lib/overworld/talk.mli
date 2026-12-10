(** Talking and scenes on FireRed: A to the person or thing the player faces,
    then the talk settle ({!Scene_readings.settle}); a scene is the settle
    alone. The fork's AutoStory [talk] and [scene] events. *)

val press_a : unit -> Wire.command
(** A as a talk presses it: held 160 ms, then 500 ms for the text box to open.
*)

val talk :
  log:(string -> unit) -> unit -> (unit, Pokemon_engine.Failure.cause) result
(** Ends at a quiet overworld, or at a battle (a trainer's, which the plan's
    next event fights); fails as [not_settled]. *)

val talk_wanderer :
  log:(string -> unit) -> unit -> (unit, Pokemon_engine.Failure.cause) result
(** Presses A repeatedly until a wandering NPC steps in front of the player and
    opens a dialog box, then runs the talk settle. *)

val pick_up :
  log:(string -> unit) -> unit -> (unit, Pokemon_engine.Failure.cause) result
(** A to the faced item ball or hidden item: its text box must show within
    {!item_text_ms}, or it fails as [nothing_picked_up] (a walk that ended a
    tile short faces nothing: A shows no box, and the plan would go on as if
    picked up). Then the talk settle. *)

val item_text_ms : int

val scene :
  log:(string -> unit) -> unit -> (unit, Pokemon_engine.Failure.cause) result

val answer :
  log:(string -> unit) ->
  yes:bool ->
  unit ->
  (unit, Pokemon_engine.Failure.cause) result
(** The plan's [answer] event: A to the person faced, the Yes/No question their
    text comes to answered ({!Menu_input.answer_yes} for YES; NO is the talk
    itself, whose B answers NO), then the talk settle, as {!talk}. Fails as
    [no_question]; the plan has no [talk] before it, unlike the fork's. *)

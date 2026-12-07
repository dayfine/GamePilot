type reading = { choice : bool; page : bool; past_choice : bool }
type move = Pick | Next_page | Answered | Wait

(* As the fork's [SceneTimeline::classify] and [scene_screen_action]. A
   choice box is also a text box ([ScreenObservation]), so it is looked at
   first. *)
let move ~pressed look =
  if look.choice then Pick
    (* A capture can show the game 160-335 ms late, so a press may already have
     taken the default; the fork sees the choice before pressing on. *)
  else if pressed && look.past_choice then Answered
  else if look.page then Next_page
  else Wait

(* pret FourIsland_EventScript_DaycareEggWaiting: DayCare_Text_DoYouWantEgg
   (YES/NO), on NO DayCare_Text_IWillKeepDoYouWantIt (YES/NO), on NO
   DayCare_Text_IllKeepIt and RejectEggFromDayCare. *)

module M = Menu_input

let name = "daycare_decline_egg"

type outcome = Declined | No_egg
type game_steps = { talk_to_man : unit -> bool; decline_egg : unit -> unit }

let decline steps =
  if steps.talk_to_man () then (
    steps.decline_egg ();
    Declined)
  else No_egg

let describe = function
  | Declined -> "Day Care: the man's egg declined."
  | No_egg -> "Day Care: no egg waiting (no talk below his egg spot)."

(* His first line prints within a second of the A; an empty tile ahead shows
   nothing. *)
let talk_wait_ms = 1500

let talk_to_man () =
  M.press Wire.A;
  match
    Effects.await ~timeout_ms:talk_wait_ms Frlg_readers.Dialog.dialog_up
  with
  | Holds _ -> true
  | Timeout -> false

let decline_egg ~log () =
  M.answer_no ~code:"daycare_no_egg_question" "the Day Care man's egg question";
  M.answer_no ~code:"daycare_no_egg_question"
    "the Day Care man's keep-it question";
  M.settle_back ~label:"Day Care man" ~log

let decline_live ~log () =
  log (describe (decline { talk_to_man; decline_egg = decline_egg ~log }))

let run ~log (_ : Pokemon_engine.Plan.event) _args = M.run (decline_live ~log)
let handlers ~log = [ (name, run ~log) ]

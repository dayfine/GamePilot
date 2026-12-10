module M = Frlg_actions.Menu_input

(* The battle is over once no battle screen shows; the flee is done once the
   overworld is quiet and takes input again: the closed-menu settle, as no
   text or scene follows a flee. *)
let flee_body ~log () =
  match
    Pokemon_battle.Wild_flee.run (Frlg_battle.Battle_steps.make ()) ~log
  with
  | Fled _ as fled ->
      log ("Wild battle: " ^ Pokemon_battle.Wild_flee.describe fled ^ ".");
      M.settle_closed ~label:"flee" ~log
  | Not_fled why -> M.fail "not_fled" why

let flee ~log () =
  Effects.with_probes Frlg_battle.Battle_look.probes (fun () ->
      M.run (flee_body ~log))

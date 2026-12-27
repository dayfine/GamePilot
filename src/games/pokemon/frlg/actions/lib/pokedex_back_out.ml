open Frlg_readers
module M = Menu_input

(* AREA page, entry, list, contents, Start menu: five screens, and a B the game
   drops as a screen comes back (seen on the list) costs one more. *)
let presses = 8
let press_ms = 1000

(* Blind: an entry page has no reader, and the picture may run late. *)
let press_out () =
  let b = M.hold ~hold_ms:M.button_hold_ms ~cooldown_ms:press_ms Wire.B in
  ignore (Effects.submit (List.init presses (fun _ -> b)) : Wire.batch_done)

(* START opens its menu from the overworld and from no page of the Pokédex. *)
let check_overworld ~log =
  Menu_cursor.open_start_menu ();
  M.close "the Start menu" Start_menu.start_menu_open;
  M.settle_closed ~label:"pokedex backed out" ~log

let not_closed cause =
  Pokemon_engine.Failure.cause "pokedex_not_closed"
    ("the overworld did not come back: "
    ^ Pokemon_engine.Failure.cause_to_string cause)

let run ~log =
  M.run (fun () ->
      press_out ();
      check_overworld ~log)
  |> Result.map_error not_closed

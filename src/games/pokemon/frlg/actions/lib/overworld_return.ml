module M = Menu_input

let timeout_ms = 20000.
let b_presses = 5
let b_release_ms = 340

let press_b () =
  for _ = 1 to b_presses do
    M.press ~cooldown_ms:b_release_ms Wire.B
  done

let rec mash ~deadline =
  if Effects.now () > deadline then
    M.fail "not_closed" "the overworld did not come back within 20 s"
  else press_and_look ~deadline

and press_and_look ~deadline =
  press_b ();
  if not (Game_save.overworld_shows ()) then mash ~deadline

let mash_until_overworld ~log () =
  log "B until the overworld.";
  Effects.with_probes Frlg_readers.Start_menu.probes (fun () ->
      mash ~deadline:(Effects.now () +. timeout_ms))

let handlers ~log =
  [
    ( "close_trainer_card",
      fun (_ : Pokemon_engine.Plan.event) (_ : Json_field.obj) ->
        M.run (mash_until_overworld ~log) );
  ]

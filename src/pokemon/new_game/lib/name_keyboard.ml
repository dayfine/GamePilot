module Input = Switch.Menu_input

type 'screen reads = {
  shown : 'screen -> bool;
  cursor : 'screen -> Switch.Code_keyboard.key option;
  text_pixels : 'screen -> int;
}

let wait_until_shown steps reads =
  let keyboard_wait_ms = 20_000 and keyboard_settle_ms = 1000 in
  if Input.wait_for steps ~timeout_ms:keyboard_wait_ms reads.shown then (
    Input.wait steps keyboard_settle_ms;
    Ok ())
  else Error "the name keyboard did not show within 20 s of the look's choice."

let typing_steps (steps : _ Input.game_steps) ~log reads :
    Switch.Keyboard_typing.game_steps =
  {
    read_cursor = (fun () -> reads.cursor (steps.read_screen ()));
    read_text_pixels = (fun () -> reads.text_pixels (steps.read_screen ()));
    submit = steps.submit;
    log;
  }

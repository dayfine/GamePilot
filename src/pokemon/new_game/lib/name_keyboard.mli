(** The handoff from a Pokémon new game to the Switch's name keyboard
    ({!Switch.Keyboard_typing}): the keyboard must show within 20 s, then 1 s
    for it to slide in (presses while it slides are dropped); the typing reads
    the cursor and the text field on the game's own screen read. Moved out of
    PLZA's new game (PokemonLZA_AutoStoryNewGame.cpp's type_name) for the second
    game's new game. *)

type 'screen reads = {
  shown : 'screen -> bool;  (** The keyboard is on screen. *)
  cursor : 'screen -> Switch.Code_keyboard.key option;
      (** {!Switch.Code_keyboard.cursor}. *)
  text_pixels : 'screen -> int;  (** {!Switch.Keyboard_typing.text_pixels}. *)
}
(** The keyboard as the game's screen read gives it. *)

val wait_until_shown :
  'screen Switch.Menu_input.game_steps -> 'screen reads -> (unit, string) result
(** Shown within 20 s, then 1 s waited; else [Error]
    ["the name keyboard did not show within 20 s of the look's A."]. *)

val typing_steps :
  'screen Switch.Menu_input.game_steps ->
  log:(string -> unit) ->
  'screen reads ->
  Switch.Keyboard_typing.game_steps
(** The typing's reads and presses, from the game's. *)

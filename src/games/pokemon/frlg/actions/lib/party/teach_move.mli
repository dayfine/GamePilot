(** AutoStory's [teach] game action: teaches a move from a move tutor or a TM/HM
    in the TM Case to a party member, ported from the fork's
    [PokemonFRLG_AutoStoryTeach] and [PokemonFRLG_AutoStoryTeachScreens]. *)

val handlers :
  log:(string -> unit) -> (string * Pokemon_engine.Game.game_action) list
(** Registers ["teach"]. *)

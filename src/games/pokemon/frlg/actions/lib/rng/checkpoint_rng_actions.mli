(** The RNG game actions, moved unchanged out of {!Checkpoint_game}:
    ["wild_rng"] ({!Wild_rng}), ["gift_rng"] ({!Gift_rng}) and ["static_rng"]
    ({!Static_rng}), each decoded with the program's options and the trainer IDs
    file as fallback, its Switch calibration applied on the ["switch"] frame
    model, hard-reset between attempts by the config's mode; a catch or a shiny
    gift joins the reckoned party. *)

val wild_rng : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** The wild RNG catch. *)

val gift_rng : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** The gift Pokémon RNG. *)

val static_rng : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** The static encounter RNG, catching or parked on the shiny. *)

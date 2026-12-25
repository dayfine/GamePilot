(** The plan's [relearn_move] game action: {!Relearn_move} on the game's
    screens. The relearner's own texts and questions are not read: A goes in
    only while his list shows behind them, where every question starts on YES,
    so none lands on the summary that opens next. GamePilot's own. *)

val handlers :
  log:(string -> unit) -> (string * Pokemon_engine.Game.game_action) list
(** [relearn_move], args [{"slot", "move", "forget"}], from the tile facing the
    Move Maniac. The bag must hold a Big Mushroom or two TinyMushrooms, not
    both: with both he asks which one, and nothing here answers. *)

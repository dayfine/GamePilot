(** What an event of a plan does, as the rules see it to answer
    {!Engine_rules.GAME_RULES.can_change}: one of the engine's built-in actions,
    a game action by its name, or one of the game's own actions. *)

(** An event's action, over the game's actions ['action]. *)
type 'action t =
  | Builtin of Builtin_action.t  (** [talk], [answer], [scene], [save]. *)
  | Named of string  (** A [game_action], by the plan's [action] name. *)
  | Game of 'action  (** One of the game's actions, with its args. *)

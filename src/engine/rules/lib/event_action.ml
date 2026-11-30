type 'action t =
  | Builtin of Builtin_action.t
  | Named of string
  | Game of 'action

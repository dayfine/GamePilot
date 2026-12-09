let rec for_game (game : Sv_actions.Game_choice.t) :
    Sv_rules.Action.t -> Sv_rules.Action.t = function
  | By_game { scarlet; violet } ->
      for_game game (match game with Scarlet -> scarlet | Violet -> violet)
  | action -> action

(* Both of a [by_game]'s actions are of the event's kind. *)
let rec is_walk : Sv_rules.Action.t -> bool = function
  | Walk _ -> true
  | By_game { scarlet; _ } -> is_walk scarlet
  | _ -> false

let for_run options action =
  Result.map
    (fun game -> for_game game action)
    (Sv_actions.Game_choice.of_options options)

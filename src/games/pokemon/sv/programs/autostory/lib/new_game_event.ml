module Plan = Sv_engine.Plan

let ( let* ) = Result.bind

let choices ~options args =
  let* c = Sv_actions.New_game_choices.of_args args in
  let* c = Sv_actions.New_game_choices.over_options options c in
  match Sv_actions.New_game_choices.problem c with
  | Some p -> Error p
  | None -> Ok c

let new_game_args (event : Plan.event) =
  match (event.kind, event.way) with
  | Named_action args, Some "new_game" -> Some args
  | _ -> None

let of_checkpoint ~options (checkpoint : Plan.checkpoint) =
  match List.find_map new_game_args checkpoint.events with
  | None -> Ok None
  | Some args ->
      Result.map_error
        (fun e -> checkpoint.checkpoint_id ^ ": " ^ e)
        (Result.map Option.some (choices ~options args))

let starts_from_home (checkpoint : Plan.checkpoint) =
  List.exists (fun e -> Option.is_some (new_game_args e)) checkpoint.events

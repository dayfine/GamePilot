open Plza_story
module Failure = Engine_run.Failure
module Plan = Plza_engine.Plan
module Args = Pokemon_new_game.New_game_args

let bad_args (event : Plan.event) detail =
  Error (Failure.cause ~repeats:true "bad_args" (event.id ^ ": " ^ detail))

let language_choice tag =
  Option.to_result
    (New_game_choices.of_tag tag)
    ~none:
      ("language is one of "
      ^ String.concat ", " New_game_choices.tags
      ^ ", not " ^ tag)

(* 00.00-new-game's choices: "language" (a tag), "look" (1 to 8) and "name", each
   optional, the fork's default when absent. *)
let choices ~options (event : Plan.event) (args : Json_field.obj) =
  match Args.of_args ~language:language_choice args with
  | Error detail -> bad_args event detail
  | Ok plan_args ->
      Ok
        (New_game_options.over options
           (New_game_options.over plan_args New_game_choices.default))

let playable (checkpoint : Plan.checkpoint) c =
  match New_game_choices.problem c with
  | None -> Ok c
  | Some why -> Error (checkpoint.checkpoint_id ^ ": " ^ why)

let checked ~options checkpoint event args =
  Result.bind
    (Result.map_error Failure.cause_to_string (choices ~options event args))
    (playable checkpoint)

(* The choices [event] plays, when it is a new game. *)
let event_choices ~options checkpoint (event : Plan.event) =
  match (event.kind, event.way) with
  | Named_action args, Some "new_game" ->
      Some (checked ~options checkpoint event args)
  | _ -> None

let series_choices ~options checkpoints =
  let found =
    List.concat_map
      (fun (cp : Plan.checkpoint) ->
        List.filter_map (event_choices ~options cp) cp.events)
      checkpoints
  in
  if found = [] && New_game_options.given options then
    Error Args.refused_options
  else Engine_expand.Table_decode.all_ok found

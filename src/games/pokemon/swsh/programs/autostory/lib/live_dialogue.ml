open Swsh_readers
module Failure = Engine_run.Failure
module F = Json_field

let ( let* ) = Result.bind
let ( let+ ) = F.( let+ )
let talk_action = "talk_to_choice"
let args_where = "talk_to_choice.args."

type t = {
  prepare : (unit, Failure.cause) result Lazy.t;
  close_menu : unit -> (unit, Failure.cause) result;
}

let unknown_prompt name =
  Failure.cause ~repeats:true "unknown_dialogue_prompt" name

let unknown_objective name =
  Failure.cause ~repeats:true "unknown_scene_objective" name

let read (find : string -> 'a option) missing name =
  match find name with Some value -> Ok value | None -> Error (missing name)

let prompt name = read Dialogue_screen.prompt unknown_prompt name

let objective = function
  | None -> Ok None
  | Some name ->
      let+ value = read Dialogue_screen.objective unknown_objective name in
      Some value

let templates_of_prompt name =
  match Dialogue_screen.prompt name with
  | Some p -> Dialogue_screen.prompt_templates p
  | None -> []

let event_templates (event : Swsh_engine.Plan.event) =
  match (event.kind, event.way) with
  | Named_action args, Some name when name = talk_action -> (
      match F.string ~where:args_where "prompt" args with
      | Ok name -> templates_of_prompt name
      | Error _ -> [])
  | Answer _, Some name -> templates_of_prompt name
  | Scene, Some name -> Option.to_list (Dialogue_screen.objective name)
  | _ -> []

let probe ~picture template =
  match Repo_io.Repo_files.read_bytes (Dialogue_screen.file template) with
  | Error msg ->
      Error (Failure.cause ~repeats:true "missing_dialogue_asset" msg)
  | Ok bytes ->
      let hash = Effects.upload_template bytes in
      Ok (Dialogue_screen.probe ~picture template ~hash)

let prepare ~picture ~subscribed templates =
  let+ probes = F.map_list (probe ~picture) templates in
  let probes = List.filter_map Fun.id probes in
  if probes <> [] then subscribed := Effects.subscribe probes

let templates events =
  List.concat_map event_templates events
  |> List.fold_left
       (fun acc template ->
         if List.mem template acc then acc else template :: acc)
       []
  |> List.rev

let with_dialogue ~picture ~events ~close_menu f =
  let subscribed = ref [] in
  let prepare = lazy (prepare ~picture ~subscribed (templates events)) in
  let result = f { prepare; close_menu } in
  (* This session belongs to one checkpoint. Its connection also releases
     probes if the attempt is interrupted. *)
  if !subscribed <> [] then
    ignore (Effects.unsubscribe !subscribed : string list);
  result

let read_screen ?prompt ?objective () : Dialogue_control.screen =
  let frame = Switch.Fresh_frame.read () in
  let seen reader = Option.fold ~none:false ~some:reader frame in
  {
    question_ready =
      Option.fold ~none:false
        ~some:(fun p -> seen (Dialogue_screen.question_ready p))
        prompt;
    yes_selected =
      Option.fold ~none:false
        ~some:(fun p -> seen (Dialogue_screen.yes_selected p))
        prompt;
    dialog = seen (fun m -> Dialog_box.read m <> No_dialog);
    main_menu = seen Main_menu.shown;
    objective_shown =
      Option.fold ~none:true
        ~some:(fun o -> seen (Dialogue_screen.shown o))
        objective;
  }

let game_steps t ?prompt ?objective () : Dialogue_control.game_steps =
  {
    read_screen = read_screen ?prompt ?objective;
    submit = (fun cmds -> ignore (Effects.submit cmds));
    now = Effects.now;
    close_menu = t.close_menu;
  }

let turn_arg args =
  let* value = F.object_opt ~where:args_where "retry_turn" args in
  let where = args_where ^ "retry_turn." in
  let leg fields =
    let* () =
      Engine_plan_format.Plan_fields.known_fields_only ~where
        [ "heading_deg"; "duration_ms" ]
        fields
    in
    let* angle = F.int ~where "heading_deg" fields in
    let* walk_ms = F.int ~where "duration_ms" fields in
    if walk_ms <= 0 then F.error "%sduration_ms must be positive." where
    else Ok Engine_rules.Stick_leg.{ angle_deg = float_of_int angle; walk_ms }
  in
  F.map_option leg value

let talk_args args =
  let where = args_where in
  let* () =
    Engine_plan_format.Plan_fields.known_fields_only ~where
      [ "prompt"; "retry_turn" ] args
  in
  let* name = F.string ~where "prompt" args in
  let+ retry_turn = turn_arg args in
  (name, retry_turn)

let talk_to_choice t _ args =
  let* name, retry_turn =
    Result.map_error
      (Failure.cause ~repeats:true "bad_dialogue_args")
      (talk_args args)
  in
  let* prompt = prompt name in
  let* () = Lazy.force t.prepare in
  Dialogue_control.talk_to_choice (game_steps t ~prompt ()) ~retry_turn

let answer t ~prompt_name ~yes =
  match (yes, prompt_name) with
  | false, _ ->
      Error
        (Failure.cause ~repeats:true "unsupported_answer"
           "SwSh only reads a selected Yes")
  | true, None ->
      Error
        (Failure.cause ~repeats:true "missing_dialogue_prompt"
           "SwSh answer requires a prompt name in action")
  | true, Some name ->
      let* prompt = prompt name in
      let* () = Lazy.force t.prepare in
      Dialogue_control.answer_yes (game_steps t ~prompt ())

let scene t ~objective_name =
  let* objective = objective objective_name in
  let* () = Lazy.force t.prepare in
  Dialogue_control.scene (game_steps t ?objective ())

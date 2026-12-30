module F = Json_field
open Plan_fields

let format = "gamepilot-checkpoint/1"
let old_format = "pokesim-authored-checkpoint/1"
let ( let* ) = F.( let* )
let ( let+ ) = F.( let+ )

(* Each record's fields are read last field first, the order in which the
   decoder that raised read them, so a plan with two bad fields reports the
   same one. *)
module Make
    (T : Engine_rules.GAME_RULES)
    (C : Plan_format.PLAN_FORMAT with module T = T) =
struct
  module Plan = Engine_plan.Plan.Make (T) (Raw_json)

  let format = format

  let pose path value =
    let* fields = F.as_object path value in
    C.pose_of_plan ~where:(path ^ ".") fields

  let start path value =
    let* fields = F.as_object path value in
    C.start_of_plan ~where:(path ^ ".") fields

  let list_of ~where key args read =
    let* () = required ~where key args in
    F.records ~where key args read

  (* The engine's built-in actions are still the plan's own kinds, read by their
     piece's decoder. *)
  let builtin : Engine_rules.Builtin_action.t -> Plan.kind = function
    | Talk -> Talk
    | Answer yes -> Answer yes
    | Scene -> Scene
    | Save -> Save

  let builtin_kind read ~where args = Result.map builtin (read ~where args)

  let game_kind read ~where args =
    Result.map (fun action -> Plan.Game action) (read ~where args)

  let event_fields =
    [
      "id";
      "kind";
      "why";
      "action";
      "args";
      "skip_if";
      "declared_after";
      "once_per_save";
      "time_limit_s";
      "when";
      "then";
      "else";
    ]

  let has_branch_fields obj =
    Option.is_some (F.find "when" obj)
    || Option.is_some (F.find "then" obj)
    || Option.is_some (F.find "else" obj)

  let check_no_branch_fields ~where obj =
    if has_branch_fields obj then
      F.error "%swhen/then/else are only valid on a \"branch\" event." where
    else Ok ()

  let branch_when ~where obj =
    let* flag = F.string ~where "when" obj in
    if flag = "" then F.error "%swhen is empty." where else Ok flag

  let optional_event_list ~where key obj read =
    match F.find key obj with
    | None -> Ok []
    | Some _ -> F.records ~where key obj read

  let event_id ~where obj =
    let* id = F.string ~where "id" obj in
    if id = "" then F.error "%sid is empty." where else Ok id

  let event_way ~where obj =
    let+ named = F.string_opt ~where "action" obj in
    match named with Some "" -> None | named -> named

  let time_limit_s ~where obj =
    let* limit = optional ~where "time_limit_s" obj F.int in
    match limit with
    | Some n when n < 1 ->
        F.error "%stime_limit_s is %d, not 1 or more." where n
    | limit -> Ok limit

  let rec branch_kind ~game ~where obj way : (Plan.kind, string) result =
    if way <> None then
      F.error "%saction is not valid on a \"branch\" event." where
    else if Option.is_some (F.find "args" obj) then
      F.error "%sargs is not valid on a \"branch\" event." where
    else
      let* when_ = branch_when ~where obj in
      let* then_ = list_of ~where "then" obj (event ~game) in
      let* else_ = optional_event_list ~where "else" obj (event ~game) in
      if then_ = [] && else_ = [] then
        F.error "%sbranch has neither then nor else events." where
      else Ok (Plan.Branch { when_; then_; else_ })

  and kind ~game ~where obj way : (Plan.kind, string) result =
    let* name = F.string ~where "kind" obj in
    if name = "branch" then branch_kind ~game ~where obj way
    else
      let* () = check_no_branch_fields ~where obj in
      let* args = F.object_opt ~where "args" obj in
      let args = Option.value ~default:[] args in
      let args_where = where ^ "args." in
      match
        (name, Builtin_action_decode.of_plan name, C.action_of_plan ~game name)
      with
      | "game_action", _, _ when way = None ->
          F.error "%saction is missing: a game_action names its action." where
      | "game_action", _, _ -> Ok (Plan.Named_action args)
      | _, Some read, _ -> builtin_kind read ~where:args_where args
      | _, None, Some read -> game_kind read ~where:args_where args
      | _, None, None ->
          F.error "%skind \"%s\" is not a built-in event kind." where name

  and event ~game ~where obj : (Plan.event, string) result =
    let* () = known_fields_only ~where event_fields obj in
    let* time_limit_s = time_limit_s ~where obj in
    let* id = event_id ~where obj in
    let* way = event_way ~where obj in
    let* once_per_save = F.bool_or ~where ~default:false "once_per_save" obj in
    let* declared_after =
      F.map_option
        (pose (where ^ "declared_after"))
        (F.find "declared_after" obj)
    in
    let* skip_if =
      Option.fold ~none:(Ok [])
        ~some:(F.strings (where ^ "skip_if"))
        (F.find "skip_if" obj)
    in
    let* why = F.string_opt ~where "why" obj in
    let+ kind = kind ~game ~where obj way in
    {
      Plan.id;
      kind;
      way;
      why = Option.value ~default:"" why;
      skip_if;
      declared_after;
      once_per_save;
      time_limit_s;
    }

  (* The first event whose id an earlier one has: its index, id and the
     earlier index. *)
  let rec first_repeat seen i = function
    | [] -> None
    | (event : Plan.event) :: rest -> (
        match List.assoc_opt event.id seen with
        | Some first -> Some (i, event.id, first)
        | None -> first_repeat ((event.id, i) :: seen) (i + 1) rest)

  let check_unique_ids ~where (events : Plan.event list) =
    match first_repeat [] 0 (Plan.flatten_events events) with
    | Some (i, id, first) ->
        F.error "%sevents[%d].id \"%s\" repeats events[%d]." where i id first
    | None -> Ok ()

  let checkpoint ~game ~where obj : (Plan.checkpoint, string) result =
    let* () =
      known_fields_only ~where
        [ "id"; "title"; "start"; "events"; "metadata" ]
        obj
    in
    let* checkpoint_id = event_id ~where obj in
    let* events = list_of ~where "events" obj (event ~game) in
    let* () = check_unique_ids ~where events in
    let* start = F.map_option (start (where ^ "start")) (F.find "start" obj) in
    let+ title = F.string ~where "title" obj in
    { Plan.checkpoint_id; title; start; events }

  (* The metadata's "retries": attempts of a run after its first fails. *)
  let retries ~where = function
    | None -> Ok Plan.default_retries
    | Some metadata -> (
        let* retries = optional ~where "retries" metadata F.int in
        match retries with
        | None -> Ok Plan.default_retries
        | Some n when n >= 0 -> Ok n
        | Some n -> F.error "%sretries is %d, not 0 or more." where n)

  (* Retries belong to the metadata; under "execution" nothing reads them. *)
  let no_execution_retries ~where execution =
    if Option.is_some (F.find "retries" execution) then
      F.error "%sexecution.retries is not read: put it in metadata." where
    else Ok ()

  let promises ~where obj = C.postconditions_of_plan ~where obj

  let repeat_of ~where obj : (Plan.repeat, string) result =
    let* () =
      known_fields_only ~where
        [ "until"; "max_rounds"; "rounds_are_enough" ]
        obj
    in
    let* max_rounds = F.int ~where "max_rounds" obj in
    if max_rounds < 1 then
      F.error "%smax_rounds is %d, not 1 or more." where max_rounds
    else
      let* until = object_field ~where "until" obj in
      let* rounds_are_enough =
        F.bool_or ~where ~default:false "rounds_are_enough" obj
      in
      let+ until = promises ~where:(where ^ "until.") until in
      { Plan.until; max_rounds; rounds_are_enough }

  (* The metadata's "repeat": {"until": postconditions, "max_rounds": n,
     "rounds_are_enough": bool (optional)}. *)
  let repeat ~where = function
    | None -> Ok None
    | Some m ->
        let* repeat = F.object_opt ~where "repeat" m in
        F.map_option (repeat_of ~where:(where ^ "repeat.")) repeat

  (* The metadata's "postconditions"; [None] when it states none. *)
  let postconditions ~where = function
    | None -> Ok None
    | Some m ->
        let* promised =
          F.object_opt ~where:(where ^ "metadata.") "postconditions" m
        in
        F.map_option
          (promises ~where:(where ^ "metadata.postconditions."))
          promised

  (* The plan's promises name where it ends ([T.end_place]). *)
  let ends_in_place (plan : Plan.t) =
    Option.is_some (Option.bind plan.postconditions T.end_place)

  let check_format ~where obj =
    let* named = F.string ~where "format" obj in
    if named <> format && named <> old_format then
      F.error "%sformat is \"%s\", not %s." where named format
    else Ok ()

  (* The checkpoint's metadata, or else the plan's, with the prefix of the
     object that holds it. *)
  let metadata ~where ~inner_where ~inner obj =
    let* inner_metadata = F.object_opt ~where:inner_where "metadata" inner in
    match inner_metadata with
    | Some metadata -> Ok (Some metadata, inner_where)
    | None ->
        let+ metadata = F.object_opt ~where "metadata" obj in
        (metadata, where)

  let check_repeat_ends_where_it_starts ~metadata_where plan =
    if ends_in_place plan && Option.is_some plan.Plan.repeat then
      F.error
        "%smetadata.postconditions name an end place on a repeated checkpoint: \
         a round ends where it starts."
        metadata_where
    else Ok plan

  let plan ~where obj : (Plan.t, string) result =
    let* () =
      known_fields_only ~where
        [ "format"; "game"; "checkpoint"; "execution"; "metadata" ]
        obj
    in
    let* () = check_format ~where obj in
    let* inner = object_field ~where "checkpoint" obj in
    let inner_where = where ^ "checkpoint." in
    let* metadata, metadata_where = metadata ~where ~inner_where ~inner obj in
    let* repeat = repeat ~where:(metadata_where ^ "metadata.") metadata in
    let* retries = retries ~where:(metadata_where ^ "metadata.") metadata in
    let* postconditions = postconditions ~where:metadata_where metadata in
    let* execution = object_field ~where "execution" obj in
    let* () = no_execution_retries ~where execution in
    (* The game before the events: their readers check args against it. *)
    let* game = F.string ~where "game" obj in
    let* checkpoint = checkpoint ~game ~where:inner_where inner in
    check_repeat_ends_where_it_starts ~metadata_where
      (Plan.make ?metadata ?postconditions ~retries ?repeat ~game ~checkpoint
         ~execution ())

  let decode ~source json =
    let where = source ^ ": " in
    let* obj = F.as_object source json in
    plan ~where obj

  let load path =
    match Yojson.Safe.from_file path with
    | json -> decode ~source:(Filename.basename path) json
    | exception Yojson.Json_error message ->
        Error (Filename.basename path ^ ": " ^ message)
    | exception Sys_error message -> Error message
end

module F = Json_field

let ( let* ) = Result.bind
let ( let+ ) = F.( let+ )

type on_failure = Stop | Next_iteration
type option_decl = { key : string; selects : string; doc : string }

type step_spec = {
  program : string;
  options : (string * string) list;
  always : bool;
}

type t = {
  id : string;
  title : string;
  options : option_decl list;
  for_each : (string * string) list list;
  steps : step_spec list;
  on_failure : on_failure;
}

let format = "gamepilot-sequence/1"
let where = "sequence.json: "

let on_failure_to_string = function
  | Stop -> "stop"
  | Next_iteration -> "next_iteration"

let on_failure_of_string ~where = function
  | "stop" -> Ok Stop
  | "next_iteration" -> Ok Next_iteration
  | s -> F.error "%son_failure is %S, not stop or next_iteration" where s

let string_map ~where obj =
  F.map_list
    (fun (k, v) ->
      match v with
      | `String s -> Ok (k, s)
      | _ -> F.error "%s%s must be a string" where k)
    obj

let option_decl ~where obj =
  let* doc = F.string ~where "doc" obj in
  let* selects = F.string ~where "selects" obj in
  let+ key = F.string ~where "key" obj in
  { key; selects; doc }

let step_spec ~where obj =
  let* always = F.bool_or ~where ~default:false "always" obj in
  let* opts_obj = F.object_opt ~where "options" obj in
  let* options =
    match opts_obj with
    | None -> Ok []
    | Some o -> string_map ~where:(where ^ "options.") o
  in
  let+ program = F.string ~where "program" obj in
  { program; options; always }

let for_each_row ~where = function
  | `Assoc o -> string_map ~where o
  | _ -> F.error "%seach for_each entry must be an object" where

let for_each ~where top =
  match F.find "for_each" top with
  | None -> Ok []
  | Some (`List rows) ->
      F.map_list
        (fun (i, r) ->
          for_each_row ~where:(Printf.sprintf "%sfor_each[%d]." where i) r)
        (List.mapi (fun i r -> (i, r)) rows)
  | Some _ -> F.error "%sfor_each must be a list" where

let options_of ~where top =
  if F.has "options" top then F.records ~where "options" top option_decl
  else Ok []

let check_non_empty seq =
  if seq.id = "" then Error (where ^ "id must not be empty")
  else if seq.steps = [] then Error (where ^ "steps must not be empty")
  else Ok seq

let of_json json =
  let* top = F.as_object where json in
  let* given = F.string ~where "format" top in
  if given <> format then F.error "%sformat is %S, not %S" where given format
  else
    let* id = F.string ~where "id" top in
    let* title = F.string ~where "title" top in
    let* options = options_of ~where top in
    let* for_each = for_each ~where top in
    let* steps = F.records ~where "steps" top step_spec in
    let* on_failure_str = F.string_opt ~where "on_failure" top in
    let* on_failure =
      match on_failure_str with
      | None -> Ok Stop
      | Some s -> on_failure_of_string ~where s
    in
    check_non_empty { id; title; options; for_each; steps; on_failure }

let option_decl_to_json o =
  `Assoc
    [
      ("key", `String o.key);
      ("selects", `String o.selects);
      ("doc", `String o.doc);
    ]

let string_map_to_json pairs =
  `Assoc (List.map (fun (k, v) -> (k, `String v)) pairs)

let step_to_json s =
  let fields = [ ("program", `String s.program) ] in
  let fields =
    if s.options = [] then fields
    else fields @ [ ("options", string_map_to_json s.options) ]
  in
  let fields =
    if s.always then fields @ [ ("always", `Bool true) ] else fields
  in
  `Assoc fields

let to_json seq =
  let fields =
    [
      ("format", `String format);
      ("id", `String seq.id);
      ("title", `String seq.title);
    ]
  in
  let fields =
    if seq.options = [] then fields
    else
      fields @ [ ("options", `List (List.map option_decl_to_json seq.options)) ]
  in
  let fields =
    if seq.for_each = [] then fields
    else
      fields
      @ [ ("for_each", `List (List.map string_map_to_json seq.for_each)) ]
  in
  `Assoc
    (fields
    @ [
        ("steps", `List (List.map step_to_json seq.steps));
        ("on_failure", `String (on_failure_to_string seq.on_failure));
      ])

let load path = Result.bind (Repo_io.Json_file.read path) of_json

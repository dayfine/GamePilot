module F = Json_field

let ( let* ) = Result.bind
let ( let+ ) = F.( let+ )

type target = Program of string | Plan_dir of string

type step = {
  target : target;
  checkpoint : string;
  options : (string * string) list;
}

type entry = {
  id : string;
  title : string option;
  step : step;
  attempts : int;
  on_pass : step list;
}

type group = { rounds : int; entries : entry list }

type t = {
  id : string;
  title : string;
  miss_reasons : string list;
  groups : group list;
}

let format = "gamepilot-queue/1"
let entries t = List.concat_map (fun g -> g.entries) t.groups
let target_name = function Program p -> p | Plan_dir d -> d

let string_map ~where obj =
  F.map_list
    (fun (k, v) ->
      match v with
      | `String s -> Ok (k, s)
      | _ -> F.error "%s%s must be a string" where k)
    obj

let options_of ~where obj =
  let* o = F.object_opt ~where "options" obj in
  match o with
  | None -> Ok []
  | Some o -> string_map ~where:(where ^ "options.") o

(* The step's own options replace the queue's of the same key. *)
let merge base own =
  List.filter (fun (k, _) -> not (List.mem_assoc k own)) base @ own

let target ~where obj =
  let* program = F.string_opt ~where "program" obj in
  let* plan_dir = F.string_opt ~where "plan_dir" obj in
  match (program, plan_dir) with
  | Some p, None -> Ok (Program p)
  | None, Some d -> Ok (Plan_dir d)
  | _ -> F.error "%sgive one of program or plan_dir" where

let step ~base ~where obj =
  let* target = target ~where obj in
  let* options = options_of ~where obj in
  let+ checkpoint = F.string ~where "checkpoint" obj in
  { target; checkpoint; options = merge base options }

let positive ~where ~default key obj =
  if not (F.has key obj) then Ok default
  else
    let* n = F.int ~where key obj in
    if n >= 1 then Ok n else F.error "%s%s must be at least 1" where key

let entry ~base ~where obj =
  let* on_pass = F.records ~where "on_pass" obj (step ~base) in
  let* first = step ~base ~where obj in
  let* attempts = positive ~where ~default:1 "attempts" obj in
  let* title = F.string_opt ~where "title" obj in
  let+ id = F.string_opt ~where "id" obj in
  {
    id = Option.value id ~default:first.checkpoint;
    title;
    step = first;
    attempts;
    on_pass;
  }

let item ~base ~where obj =
  if F.has "entries" obj then
    let* rounds = positive ~where ~default:1 "rounds" obj in
    let* entries = F.records ~where "entries" obj (entry ~base) in
    if entries = [] then F.error "%sentries must not be empty" where
    else Ok { rounds; entries }
  else
    let+ e = entry ~base ~where obj in
    { rounds = 1; entries = [ e ] }

let rec first_duplicate = function
  | [] -> None
  | x :: rest -> if List.mem x rest then Some x else first_duplicate rest

let check t =
  let ids = List.map (fun (e : entry) -> e.id) (entries t) in
  match first_duplicate ids with
  | Some id -> F.error "queue.json: entry id %S is used twice" id
  | None when ids = [] -> Error "queue.json: items must not be empty"
  | None -> Ok t

let miss_reasons ~where obj =
  match F.find "miss_reasons" obj with
  | None -> Ok []
  | Some v -> F.strings (where ^ "miss_reasons") v

let of_fields ~where obj =
  let* fmt = F.string ~where "format" obj in
  if fmt <> format then F.error "%sformat is %S, not %S" where fmt format
  else
    let* id = F.string ~where "id" obj in
    let* title = F.string ~where "title" obj in
    let* base = options_of ~where obj in
    let* miss_reasons = miss_reasons ~where obj in
    let* groups = F.records ~where "items" obj (item ~base) in
    check { id; title; miss_reasons; groups }

let of_json json =
  let where = "queue.json: " in
  let* obj = F.as_object where json in
  of_fields ~where obj

let load path =
  let* json = Repo_io.Json_file.read path in
  Result.map_error (fun e -> path ^ ": " ^ e) (of_json json)

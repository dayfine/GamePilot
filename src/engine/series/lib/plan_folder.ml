let plan_suffix = ".plan.json"
let routes_subdir = "routes"

let route_dir ~plan_dir route =
  Filename.concat (Filename.concat plan_dir routes_subdir) route

let route_manifest ~plan_dir route =
  Filename.concat (Filename.concat plan_dir routes_subdir) (route ^ ".json")

let plan_file_for ~route ~plan_dir id =
  let base = Filename.concat plan_dir (id ^ plan_suffix) in
  match route with
  | None -> base
  | Some r ->
      let override =
        Filename.concat (route_dir ~plan_dir r) (id ^ plan_suffix)
      in
      if Sys.file_exists override then override else base

let plan_file ~plan_dir id = plan_file_for ~route:None ~plan_dir id

let check_unique_ids path ids =
  let rec go seen = function
    | [] -> Ok ids
    | id :: rest ->
        if List.mem id seen then
          Error (Printf.sprintf "%s: duplicate checkpoint id %S" path id)
        else go (id :: seen) rest
  in
  go [] ids

let check_files_exist ~route ~plan_dir path ids =
  let missing id =
    not (Sys.file_exists (plan_file_for ~route:(Some route) ~plan_dir id))
  in
  match List.find_opt missing ids with
  | None -> Ok ids
  | Some id ->
      Error (Printf.sprintf "%s: missing plan file for checkpoint %S" path id)

let decode_route_ids path json =
  match json with
  | `List items ->
      let rec go acc = function
        | [] -> Ok (List.rev acc)
        | `String id :: rest -> go (id :: acc) rest
        | _ :: _ -> Error (path ^ ": route manifest must be a list of strings")
      in
      go [] items
  | _ -> Error (path ^ ": route manifest must be a JSON array of checkpoint ids")

let route_ids ~plan_dir route =
  let ( let* ) = Result.bind in
  let path = route_manifest ~plan_dir route in
  let* json = Repo_io.File_io.result (fun () -> Yojson.Basic.from_file path) in
  let* ids = decode_route_ids path json in
  let* ids = check_unique_ids path ids in
  check_files_exist ~route ~plan_dir path ids

let default_checkpoint_ids dir =
  Result.map
    (fun names ->
      Array.to_list names
      |> List.filter (fun n -> Filename.check_suffix n plan_suffix)
      |> List.map (fun n -> Filename.chop_suffix n plan_suffix)
      |> List.sort Checkpoint_order.compare)
    (Repo_io.File_io.result (fun () -> Sys.readdir dir))

let checkpoint_ids_for ~route dir =
  match route with
  | None -> default_checkpoint_ids dir
  | Some r -> route_ids ~plan_dir:dir r

let checkpoint_ids dir = checkpoint_ids_for ~route:None dir

let rec drop_until id = function
  | [] -> []
  | x :: rest as all -> if x = id then all else drop_until id rest

let resolve ids id =
  if List.mem id ids then Ok id
  else
    match List.filter (String.starts_with ~prefix:(id ^ "-")) ids with
    | [ named ] -> Ok named
    | [] -> Error ("no checkpoint " ^ id)
    | named ->
        Error
          (id ^ " names more than one checkpoint: " ^ String.concat ", " named)

type selection = {
  from_id : string;
  to_id : string;
  selected : string list;
  after : string option;
  all : string list;
}

let select_resolved ids ~from_id ~to_id =
  let from = drop_until from_id ids in
  match (from, drop_until to_id from) with
  | [], _ -> Error ("no checkpoint " ^ from_id)
  | _, [] -> Error ("no checkpoint " ^ to_id ^ " at or after " ^ from_id)
  | _, _ :: after ->
      let n = List.length from - List.length after in
      Ok (List.filteri (fun i _ -> i < n) from, List.nth_opt after 0)

let select ids ~from_id ~to_id =
  let ( let* ) = Result.bind in
  let* from_id = resolve ids from_id in
  let* to_id = resolve ids to_id in
  select_resolved ids ~from_id ~to_id

let range all ~from_id ~to_id =
  let ( let* ) = Result.bind in
  let* from_id = resolve all from_id in
  let* to_id = resolve all to_id in
  let* selected, after = select_resolved all ~from_id ~to_id in
  Ok { from_id; to_id; selected; after; all }

let select_range_for ~route ~plan_dir ~from_id ~to_id =
  Result.bind (checkpoint_ids_for ~route plan_dir) (fun all ->
      range all ~from_id ~to_id)

let select_range ~plan_dir ~from_id ~to_id =
  select_range_for ~route:None ~plan_dir ~from_id ~to_id

let select_optional_range ~plan_dir ~from_id ~to_id =
  let ( let* ) = Result.bind in
  let* all = checkpoint_ids plan_dir in
  match (from_id, all) with
  | Some from_id, _ ->
      range all ~from_id ~to_id:(Option.value to_id ~default:from_id)
  | None, [] -> Error ("no *.plan.json in " ^ plan_dir)
  | None, first :: rest ->
      let last = List.fold_left (fun _ id -> id) first rest in
      range all ~from_id:first ~to_id:(Option.value to_id ~default:last)

let previous ids id =
  let rec go prev = function
    | [] -> None
    | x :: rest -> if x = id then prev else go (Some x) rest
  in
  go None ids

let load_all ~load ~plan_dir ids =
  let ( let* ) = Result.bind in
  let* rev =
    List.fold_left
      (fun acc id ->
        let* acc = acc in
        let* plan = load ~plan_dir id in
        Ok (plan :: acc))
      (Ok []) ids
  in
  Ok (List.rev rev)

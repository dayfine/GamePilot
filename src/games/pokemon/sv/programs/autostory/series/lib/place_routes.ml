module Walk = Sv_rules.Walk_args

let ( let* ) = Result.bind
let folder = "src/games/pokemon/sv/programs/autostory/routes/"
let file route = String.concat "/" [ folder ^ route; "places.json" ]

(* Each route an event walks, with the event's id. *)
let rec walked (e : Sv_engine.Plan.event) =
  match e.kind with
  | Game (Move (Walk { path = Walk.Way_from { route }; _ })) ->
      [ (route, e.id) ]
  | Branch { then_; else_; _ } -> List.concat_map walked (then_ @ else_)
  | _ -> []

let named (plan : Sv_engine.Plan.t) =
  let in_plan (route, event) =
    (route, plan.checkpoint.checkpoint_id ^ ", " ^ event)
  in
  List.map in_plan (List.concat_map walked plan.checkpoint.events)

let read_file route =
  let* path = Repo_io.Repo_files.require (file route) in
  Sv_walk.Place_route_file.read path

let read_one ~maps found (route, user) =
  let* found = found in
  if List.mem_assoc route found then Ok found
  else if not maps then
    Error
      (Printf.sprintf
         "%s walks by the places maps show: name the maps' folder in %s." user
         Place_map_dir.variable)
  else
    read_file route
    |> Result.map (fun read -> (route, read) :: found)
    |> Result.map_error (Printf.sprintf "%s, route %S: %s" user route)

let read ~maps plans =
  List.fold_left (read_one ~maps) (Ok []) (List.concat_map named plans)

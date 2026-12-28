module Walk = Sv_rules.Walk_args
module Decode = Sv_plan_format.Goal_route_decode

let ( let* ) = Result.bind
let folder = "src/games/pokemon/sv/programs/autostory/"

(* Each route an event walks, with the event's id. *)
let rec walked (e : Sv_engine.Plan.event) =
  match e.kind with
  | Game (Move (Walk { path = Walk.Named_route { route }; _ })) ->
      [ (route, e.id) ]
  | Branch { then_; else_; _ } -> List.concat_map walked (then_ @ else_)
  | _ -> []

let named (plan : Sv_engine.Plan.t) =
  let in_plan (route, event) =
    (route, plan.checkpoint.checkpoint_id ^ ", " ^ event)
  in
  List.map in_plan (List.concat_map walked plan.checkpoint.events)

let read_file kind name decode =
  let* path =
    Repo_io.Repo_files.require (folder ^ kind ^ "/" ^ name ^ ".json")
  in
  let* json = Repo_io.Json_file.read path in
  decode ~where:(path ^ ": ") json

let read_route route =
  let ground name = read_file "grounds" name Decode.ground in
  read_file "routes" route (Decode.route ~ground)

let not_held set held =
  Printf.sprintf
    "it is drawn on the maps %s, and %s holds the maps %s. It can name a \
     folder with one folder for each set."
    set Place_map_dir.variable (String.concat ", " held)

(* Places read in other maps than the route is drawn on lie elsewhere. *)
let on_these_maps ~maps (route : Sv_rules.Goal_route.t) =
  match (route.read_by, maps) with
  | Maps { set }, _ :: _ when List.mem set maps -> Ok route
  | Maps { set }, _ :: _ -> Error (not_held set maps)
  | Maps _, [] ->
      Error
        (Printf.sprintf
           "it is walked by the places maps show: name the maps' folder in %s."
           Place_map_dir.variable)

let read_one ~maps found (route, user) =
  let* found = found in
  if List.mem_assoc route found then Ok found
  else
    Result.bind (read_route route) (on_these_maps ~maps)
    |> Result.map (fun read -> (route, read) :: found)
    |> Result.map_error (Printf.sprintf "%s, route %S: %s" user route)

let read ~maps plans =
  List.fold_left (read_one ~maps) (Ok []) (List.concat_map named plans)

let set_of (route : Sv_rules.Goal_route.t) =
  match route.read_by with Maps { set } -> set

let on_different_maps id sets =
  Printf.sprintf
    "%s: its walks' routes are drawn on different maps (%s), and a checkpoint \
     holds one set."
    id (String.concat ", " sets)

let set_walked routes (plan : Sv_engine.Plan.t) =
  let id = plan.checkpoint.checkpoint_id in
  let walked =
    List.filter_map (fun (route, _) -> List.assoc_opt route routes) (named plan)
  in
  match List.sort_uniq String.compare (List.map set_of walked) with
  | [] -> Ok None
  | [ set ] -> Ok (Some (id, set))
  | sets -> Error (on_different_maps id sets)

let sets routes plans =
  Engine_expand.Table_decode.all_ok (List.map (set_walked routes) plans)
  |> Result.map (List.filter_map Fun.id)

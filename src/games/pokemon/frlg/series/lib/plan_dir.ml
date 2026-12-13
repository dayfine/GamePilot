(* A program's plan folder (Engine_series.Plan_folder) with FRLG's plans
   loaded from it, and the plan before one. *)

open Pokemon_engine
include Engine_series.Plan_folder

let ( let* ) = Result.bind

let route_for_name ~plan_dir = function
  | Some s when s <> "squirtle" && s <> "blastoise" ->
      let manifest =
        Filename.concat (Filename.concat plan_dir "routes") (s ^ ".json")
      in
      if Sys.file_exists manifest then Some s else None
  | _ -> None

let first_route ~plan_dir names = List.find_map (route_for_name ~plan_dir) names

let route_of_options ~plan_dir options =
  first_route ~plan_dir
    [
      Run_options.find options "route";
      Run_options.find options "starter";
      Run_options.find options "sweeper";
    ]

let route_of_pairs ~plan_dir pairs =
  first_route ~plan_dir
    [
      List.assoc_opt "route" pairs;
      List.assoc_opt "starter" pairs;
      List.assoc_opt "sweeper" pairs;
    ]

let load_plan ?route ~plan_dir id =
  let* plan =
    Frlg_checkpoints.Plan_file.load (plan_file_for ~route ~plan_dir id)
  in
  let* () = Frlg_checkpoints.Checkpoint_run.check_plan plan in
  Ok plan

(* What the checkpoint before [id] promised: its postconditions. *)
let promised_before ?route ~plan_dir id =
  let* ids = checkpoint_ids_for ~route plan_dir in
  match previous ids id with
  | None -> Ok None
  | Some p ->
      Result.map
        (fun (plan : Plan.t) ->
          Some (Postconditions.stated plan.postconditions))
        (load_plan ?route ~plan_dir p)

let first_start_promise ~party before =
  if party = "" then before
  else
    Option.map
      (fun (b : Pokemon_engine.Postconditions.t) -> { b with party = None })
      before

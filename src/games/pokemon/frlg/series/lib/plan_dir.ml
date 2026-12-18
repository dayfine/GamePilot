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

let starter_route ~starter ~use_mail_glitch =
  match (starter, use_mail_glitch) with
  | (None | Some "squirtle"), (None | Some "true") ->
      Some "squirtle_mail_glitch"
  | _ -> starter

let route_of_lookup ~plan_dir lookup =
  first_route ~plan_dir
    [
      lookup "route";
      starter_route ~starter:(lookup "starter")
        ~use_mail_glitch:(lookup "use_mail_glitch");
      lookup "sweeper";
      lookup "species";
    ]

let route_of_options ~plan_dir options =
  route_of_lookup ~plan_dir (Run_options.find options)

let route_of_pairs ~plan_dir pairs =
  route_of_lookup ~plan_dir (fun k -> List.assoc_opt k pairs)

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

(* Whether the bag holds the Escape Ropes that the way back outdoors takes. *)

module Need = Frlg_checkpoints.Need

let ( let* ) = Result.bind
let escape_rope = "escape-rope"

let of_plan ~options plan =
  let* stocks = Frlg_actions.Mart_plan.load () in
  let* needs =
    Frlg_checkpoints.Plan_needs.needs ~options stocks ~before:None plan
  in
  let ropes = function
    | Need.Item_at_least { item; count; _ } when item = escape_rope -> count
    | _ -> 0
  in
  Ok (List.fold_left (fun most need -> max most (ropes need)) 0 needs)

(* Not inside a cave or building it has to leave: outdoors or at a Center. *)
let starts_free world (plan : Pokemon_engine.Plan.t) =
  match plan.checkpoint.start with
  | Some (Anywhere Outdoors) -> true
  | Some (Grid { map; _ }) ->
      Frlg_overworld.Route_target.is_outdoors world map
      || String.ends_with ~suffix:"_PokemonCenter_1F" map
  | Some _ | None -> false

(* The plan with the events of those that follow, up to the first that starts
   outdoors or at a Center: one tally, so a rope bought on the way counts for a later one. *)
let rec joined world load (plan : Pokemon_engine.Plan.t) = function
  | [] -> Ok plan
  | id :: rest ->
      let* (next : Pokemon_engine.Plan.t) = load id in
      if starts_free world next then Ok plan
      else
        let events = plan.checkpoint.events @ next.checkpoint.events in
        let checkpoint = { plan.checkpoint with events } in
        joined world load (Pokemon_engine.Plan.update ~checkpoint plan) rest

let until_free world ?route ~options ~plan_dir id =
  let load = Plan_dir.load_plan ?route ~options ~plan_dir in
  let* ids = Plan_dir.checkpoint_ids_for ~route plan_dir in
  let* plan = load id in
  let following =
    match Plan_dir.drop_until id ids with _ :: rest -> rest | [] -> []
  in
  let* whole = joined world load plan following in
  of_plan ~options whole

let too_few ~needed held =
  Printf.sprintf
    "the way back outdoors takes %d Escape Rope(s), the bag holds %d" needed
    held

let judge ~needed = function
  | Some held when held < needed -> Error (too_few ~needed held)
  | Some _ | None -> Ok ()

let count ~log =
  let module R = Frlg_checkpoints.Postcondition_reads in
  let need = Need.Item_at_least { item = escape_rope; count = 1; for_ = "" } in
  let read = R.observe ~log (Frlg_checkpoints.Preflight.to_read [ need ]) in
  List.assoc_opt escape_rope read.items

let check ~log needed =
  if needed = 0 then Ok ()
  else
    let held = count ~log in
    if held = None then log "[Start] the Escape Ropes did not read";
    judge ~needed held

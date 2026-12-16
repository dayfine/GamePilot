module Walk = Sv_rules.Walk_args

let ( let* ) = Result.bind

let unlocks_of (event : Sv_engine.Plan.event) =
  match event.kind with
  | Game (Battle (Titan_battle { unlocks; _ })) -> unlocks
  | _ -> []

let locked ~unlocked (event : Sv_engine.Plan.event) =
  match event.kind with
  | Game (Move (Walk walk)) -> (
      match Walk.walk_ability walk with
      | Some ability when not (List.mem ability unlocked) -> Some (walk, ability)
      | _ -> None)
  | _ -> None

let what (walk : Walk.t) =
  match (Walk.travel_ability walk.by, walk.path) with
  | None, Route { dash_from_px = Some _; _ } -> "\"dash_from_px\""
  | _ -> Printf.sprintf "by %S" (Walk.travel_name walk.by)

let refusal ~id (event : Sv_engine.Plan.event) (walk, ability) =
  Printf.sprintf
    "%s: event %s: %s needs Koraidon's or Miraidon's %s ability, which no \
     checkpoint before this one unlocks (a titan_battle's \"unlocks\")."
    id event.id (what walk)
    (Walk.ability_name ability)

let check_plan ~unlocked (plan : Sv_engine.Plan.t) =
  let { Sv_engine.Plan.checkpoint_id = id; events; _ } = plan.checkpoint in
  match
    List.find_map
      (fun e -> Option.map (fun l -> (e, l)) (locked ~unlocked e))
      events
  with
  | Some (event, l) -> Error (refusal ~id event l)
  | None -> Ok (unlocked @ List.concat_map unlocks_of events)

let check plans =
  let* _ =
    List.fold_left
      (fun acc plan ->
        let* unlocked = acc in
        check_plan ~unlocked plan)
      (Ok []) plans
  in
  Ok ()

module Walk = Sv_rules.Walk_args

let ( let* ) = Result.bind

let unlocks_of (event : Sv_engine.Plan.event) =
  match event.kind with
  | Game (Titan_battle { unlocks; _ }) -> unlocks
  | _ -> []

let locked ~unlocked (event : Sv_engine.Plan.event) =
  match event.kind with
  | Game (Walk { by; _ }) -> (
      match Walk.travel_ability by with
      | Some ability when not (List.mem ability unlocked) -> Some (by, ability)
      | _ -> None)
  | _ -> None

let refusal ~id (event : Sv_engine.Plan.event) (by, ability) =
  Printf.sprintf
    "%s: event %s: by %S needs Koraidon's or Miraidon's %s ability, which no \
     checkpoint before this one unlocks (a titan_battle's \"unlocks\")."
    id event.id (Walk.travel_name by)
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

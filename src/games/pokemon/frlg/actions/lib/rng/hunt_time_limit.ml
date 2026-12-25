module Plan = Pokemon_engine.Plan

let kind ~options args : string option -> Hunt_defaults.kind option = function
  | Some "wild_rng" -> Some (Wild_encounter_method.hunt_kind args)
  | Some "gift_rng" -> Some Gift
  | Some "static_rng" -> Some (Static_targets.hunt_kind ~options args)
  | Some "egg_rng" -> Egg_rng_plan.hunt_kind args
  | _ -> None

let limit_s ~options action args =
  Option.bind (kind ~options args action) (fun kind ->
      Wild_rng_plan.resolved_attempts ~where:"" ~options ~kind args
      |> Result.to_option
      |> Option.map (fun tries -> Hunt_defaults.time_limit_s kind ~tries))

let rec fill_event ~options (e : Plan.event) =
  match e.kind with
  | Branch b ->
      let fill = List.map (fill_event ~options) in
      let branch = { b with then_ = fill b.then_; else_ = fill b.else_ } in
      { e with kind = Branch branch }
  | Named_action args when Option.is_none e.time_limit_s ->
      { e with time_limit_s = limit_s ~options e.way args }
  | _ -> e

let fill ~options (plan : Plan.t) =
  let events = List.map (fill_event ~options) plan.checkpoint.events in
  Plan.update ~checkpoint:{ plan.checkpoint with events } plan

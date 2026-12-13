open Engine_rules.Event_action

module Make (T : Engine_rules.GAME_RULES) (Raw : Engine_plan.Plan.RAW) = struct
  module Plan = Engine_plan.Plan.Make (T) (Raw)

  type doing = T.Action.t Engine_rules.Event_action.t
  type progress = { ran : doing list; skipped : doing list }

  let nothing_yet = { ran = []; skipped = [] }

  let rec doings (event : Plan.event) : doing list =
    match event.kind with
    | Talk -> [ Builtin Talk ]
    | Answer yes -> [ Builtin (Answer yes) ]
    | Scene -> [ Builtin Scene ]
    | Save -> [ Builtin Save ]
    | Named_action _ -> [ Named (Option.value event.way ~default:"") ]
    | Game action -> [ Game action ]
    | Branch { then_; else_; _ } ->
        List.concat_map doings then_ @ List.concat_map doings else_

  let after event progress = function
    | `Skipped -> { progress with skipped = doings event @ progress.skipped }
    | `Ran -> { progress with ran = doings event @ progress.ran }

  let settle progress (r : Engine_postcondition.Postcondition.result) =
    let any = List.exists (fun d -> T.can_change d r) in
    if r.change <> None && any progress.skipped && not (any progress.ran) then
      Engine_postcondition.Postcondition.nothing_made r
    else r
end

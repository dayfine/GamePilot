module P = Pokemon_engine.Plan
module Catch = Frlg_actions.Roamer_catch_plan

let ( let* ) = Result.bind

let need (p : Catch.t) : Need.t =
  Catcher
    {
      species = p.catcher;
      min_level = p.catcher_level;
      moves = [ p.trap_move; p.chip_move; p.status_move ];
      for_ = "roamer_catch";
    }

let of_event (e : P.event) =
  match (e.kind, e.way) with
  | Named_action args, Some "roamer_catch" -> (
      match Catch.decode args with
      | Ok p -> Ok [ need p ]
      | Error (c : Pokemon_engine.Failure.cause) ->
          Error (e.id ^ ": " ^ c.detail))
  | _ -> Ok []

let of_plans plans =
  let events = List.concat_map (fun (p : P.t) -> p.checkpoint.events) plans in
  List.fold_left
    (fun acc e ->
      let* acc = acc in
      let* needs = of_event e in
      Ok (acc @ List.filter (fun n -> not (List.mem n acc)) needs))
    (Ok []) events

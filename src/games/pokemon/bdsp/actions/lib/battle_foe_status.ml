module Hud = Bdsp_readers.Battle_hud
module CS = Pokemon_catch.Catch_state

let shown m =
  match (Hud.foe_asleep m, Hud.foe_paralyzed m) with
  | Some true, _ -> Some CS.Asleep
  | _, Some true -> Some CS.Paralyzed
  | None, None -> None
  | _ -> Some CS.Healthy

let statused m = Option.fold ~none:false ~some:CS.is_statused (shown m)

let sample ~cycle_ms first =
  match shown first with
  | Some CS.Healthy when cycle_ms > 0 -> (
      match Effects.await ~timeout_ms:cycle_ms statused with
      | Effects.Holds m -> shown m
      | Effects.Timeout -> Some CS.Healthy)
  | status -> status

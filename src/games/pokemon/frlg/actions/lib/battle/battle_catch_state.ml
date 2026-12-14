module Hud = Frlg_readers.Battle_hud
module CS = Pokemon_catch.Catch_state

let map_foe_status : Hud.foe_status -> CS.foe_status = function
  | Hud.Healthy -> CS.Healthy
  | Hud.Asleep -> CS.Asleep
  | Hud.Paralyzed -> CS.Paralyzed
  | Hud.Other_status -> CS.Other_status

let of_frame ~turn ~active_slot ~balls_thrown ~medicines_left m : CS.t =
  let s =
    CS.observed ~turn ~active_slot
      ~active_hp_ratio:(Option.bind m Hud.player_hp_ratio)
      ~foe_hp_ratio:(Option.bind m Hud.foe_hp_ratio)
      ~foe_status:(Option.map map_foe_status (Option.bind m Hud.foe_status))
      ~balls_thrown
  in
  {
    s with
    medicines_left;
    active_status = Option.map map_foe_status (Option.bind m Hud.player_status);
  }

(* What the HUD read at the action menu, for the log: the policy statuses,
   chips and throws by it. *)
let status_name = function
  | None -> "unread"
  | Some CS.Healthy -> "healthy"
  | Some CS.Asleep -> "asleep"
  | Some CS.Paralyzed -> "paralyzed"
  | Some CS.Other_status -> "other status"

let describe (s : CS.t) =
  let hp =
    Option.fold ~none:"unread"
      ~some:(fun r -> Printf.sprintf "%.0f%%" (r *. 100.0))
      s.foe_hp_ratio
  in
  Printf.sprintf "FRLG catch: foe read HP %s, status %s; our status %s" hp
    (status_name s.foe_status)
    (status_name s.active_status)

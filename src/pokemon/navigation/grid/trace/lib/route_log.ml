(* A walk's lines:
   [Route] To the grass: plan from Route 202 (15, 25), Route 202 (16, 25): east 15 (to wall) to Route 202 (23, 25), Route 202 (30, 26); north 5 (to wall) to Route 202 (23, 24)
   [Route] Leg 1/2: east 15 (to wall) to Route 202 (23, 25), Route 202 (30, 26)
   [Route] To the grass: east 15 (to wall): ended at Route 202 (23, 25) (walked).
   [Route] To the grass: north 5 (to wall): stopped early after about 2 tiles, at Route 202 (23, 23); planning again.
   [Route] To the grass: found again at Route 202 (22, 24), after 2 hold(s).
   [Route] To the grass: arrived at Route 202 (23, 24). *)
let tag = "[Route] "

type end_basis = Walked | Assumed | Unknown

let basis_name = function
  | Walked -> "walked"
  | Assumed -> "assumed"
  | Unknown -> "unknown"

let describe = Route_tile.describe

(* "<leg> to <tiles>", as the plan and the leg lines both write a leg. *)
let planned_text (planned : Route_leg.planned) =
  Printf.sprintf "%s to %s"
    (Route_leg.to_string planned.leg)
    (describe planned.after)

let plan_line ~label ~from legs =
  let head = Printf.sprintf "%s: plan from %s:" label (describe from) in
  match legs with
  | [] -> head
  | legs -> head ^ " " ^ String.concat "; " (List.map planned_text legs)

let leg_line ~number ~count planned =
  Printf.sprintf "Leg %d/%d: %s" number count (planned_text planned)

let leg_end_line ~label ?why leg ~at basis =
  let how =
    match why with
    | None -> basis_name basis
    | Some why -> Printf.sprintf "%s: %s" (basis_name basis) why
  in
  Printf.sprintf "%s: %s: ended at %s (%s)." label (Route_leg.to_string leg)
    (describe at) how

let replan_line ~label leg ~what ~at =
  Printf.sprintf "%s: %s: %s, at %s; planning again." label
    (Route_leg.to_string leg) what (describe at)

let found_line ~label ~at ~holds =
  Printf.sprintf "%s: found again at %s, after %d hold(s)." label (describe at)
    holds

let trainer_line ~label ~who ~at =
  Printf.sprintf "%s: %s stopped us about %s." label who (describe at)

let arrived_line ~label ~at =
  Printf.sprintf "%s: arrived at %s." label (describe at)

open Catch_state

let cure_alls = [ "full-heal"; "full-restore" ]

let cures name status =
  List.mem name cure_alls
  ||
  match status with
  | Paralyzed -> List.mem name [ "parlyz-heal"; "paralyze-heal" ]
  | Asleep -> name = "awakening"
  | Healthy | Other_status -> false

let for_status policy state status =
  List.find_opt
    (fun name -> holds state name && cures name status)
    policy.status_cures

let command policy state =
  match state.active_status with
  | None | Some Healthy -> None
  | Some status ->
      Option.map
        (fun name -> Use_medicine name)
        (for_status policy state status)

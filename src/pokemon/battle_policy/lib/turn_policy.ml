include Policy_types

let reserve_cap_ratio = 0.75
let streak_limit = 2
let fill_eps = 0.01
let medicine_choice item why = Use_item { item; party_member = true; why }
let setup_choice item why = Use_item { item; party_member = false; why }

let first_in_bag bag items =
  List.find_opt (fun item -> Fight_budget.bag_count bag item > 0) items

let streak_attack_reason n =
  Printf.sprintf "attack: %d medicine turns and foe bar hasn't moved" n

let within_opt ~bag state item =
  Fight_budget.within ~bag ~budget:state.budget item

let escalate_choice ~bag state view d =
  let pick item =
    state.last_medicine <> Some item && within_opt ~bag state item
  in
  match List.find_opt pick [ "full-restore"; "max-potion" ] with
  | Some item ->
      let why =
        Printf.sprintf
          "%s: %d medicine turns, foe unmoved; KO risk %.0f <= %.0f" item
          state.medicine_streak view.hp d.normal_max
      in
      medicine_choice item why
  | None -> Attack { why = streak_attack_reason state.medicine_streak }

let row_escalate ~bag state view d =
  let stalled =
    state.medicine_streak >= streak_limit
    && state.streak_foe = view.foe_index
    && Float.abs (state.streak_fill -. view.foe_fill) <= fill_eps
  in
  if not stalled then None
  else if view.hp <= d.normal_max && d.normal_max < view.max_hp then
    Some (escalate_choice ~bag state view d)
  else Some (Attack { why = streak_attack_reason state.medicine_streak })

let row_status_at_ko_risk ~bag view d =
  let at_risk =
    view.status <> Healthy && view.hp <= d.normal_max
    && d.normal_max < view.max_hp
    && Fight_budget.bag_count bag "full-restore" > 0
  in
  if not at_risk then None
  else
    let why =
      Printf.sprintf "full-restore: %s and KO risk %.0f <= %.0f"
        (status_name view.status) view.hp d.normal_max
    in
    Some (medicine_choice "full-restore" why)

let row_asleep ~bag view =
  if view.status <> Asleep then None
  else
    match first_in_bag bag [ "awakening"; "full-heal" ] with
    | Some item -> Some (medicine_choice item (item ^ ": asleep"))
    | None -> Some (Attack { why = "attack: asleep, no cure in bag" })

let row_status_cure ~bag view d =
  if view.status = Healthy || view.status = Asleep || view.hp <= d.normal_max
  then None
  else
    let cands =
      Option.fold ~none:[ "full-heal" ]
        ~some:(fun own -> [ own; "full-heal" ])
        (cure_of view.status)
    in
    Option.map
      (fun item ->
        medicine_choice item
          (Printf.sprintf "%s for %s" item (status_name view.status)))
      (first_in_bag bag cands)

let small_ko_ok ~bag ~budget view d (item, heal_hp) =
  let not_fr = not (Float.is_infinite heal_hp && item <> "max-potion") in
  let gained = Float.min (view.max_hp -. view.hp) heal_hp in
  not_fr
  && Fight_budget.within ~bag ~budget item
  && view.hp +. gained > d.normal_max
  && gained >= d.normal_max +. d.mean

let ko_risk_fallback ~bag ~budget view d =
  let big = [ "full-restore"; "max-potion"; "hyper-potion"; "super-potion" ] in
  Option.map
    (fun item ->
      let why =
        Printf.sprintf "%s: KO risk, HP %.0f <= hit %.0f" item view.hp
          d.normal_max
      in
      medicine_choice item why)
    (List.find_opt (Fight_budget.within ~bag ~budget) big)

let ko_risk_msg item view d =
  Printf.sprintf "%s: KO risk, HP %.0f <= hit %.0f" item view.hp d.normal_max

let ko_risk_heal ~bag ~budget view d =
  match List.find_opt (small_ko_ok ~bag ~budget view d) medicines with
  | Some (item, _) -> Some (medicine_choice item (ko_risk_msg item view d))
  | None -> ko_risk_fallback ~bag ~budget view d

let finish_red_hp_fill = 0.25

let outspeeds_foe policy state view =
  match foe_of policy view with
  | Some t -> own_speed policy state view > t.speed
  | None -> false

let can_ko_first policy state view =
  outspeeds_foe policy state view
  && (view.foe_fill <= finish_red_hp_fill
     || state.spa > 0
        && state.spa >= spa_goal policy view
        &&
        match foe_of policy view with
        | Some t -> t.likely <= 0.0
        | None -> false)

let row_ko_risk policy ~bag state view d =
  if view.hp > d.normal_max then None
  else if can_ko_first policy state view then None
  else if d.normal_max >= view.max_hp then
    Some
      (Attack
         { why = "attack: foe's best hit KOs from full HP, no medicine helps" })
  else
    match ko_risk_heal ~bag ~budget:state.budget view d with
    | Some choice -> Some choice
    | None -> Some (Attack { why = "attack: KO risk and no medicine left" })

let row_surf_empty ~bag state view =
  if not view.surf_empty then None
  else
    Option.map
      (fun item -> medicine_choice item (item ^ ": Surf has no PP left"))
      (List.find_opt (within_opt ~bag state) [ "elixir"; "max-elixir" ])

let setup_candidates policy ~bag state view =
  let spa_goal = spa_goal policy view in
  let acc_goal = accuracy_goal policy state in
  [
    ( state.spa < spa_goal && within_opt ~bag state "x-special",
      "x-special",
      Printf.sprintf "X Special: SpA +%d of +%d" state.spa spa_goal );
    ( policy.goals.outspeed && state.speed < max_stage
      && (not (outsped policy state view))
      && within_opt ~bag state "x-speed",
      "x-speed",
      Printf.sprintf "X Speed: Speed %d" (own_speed policy state view) );
    ( state.accuracy < acc_goal && within_opt ~bag state "x-accuracy",
      "x-accuracy",
      Printf.sprintf "X Accuracy: Acc +%d of +%d" state.accuracy acc_goal );
  ]

let need_guard policy ~bag state threat =
  let lowers =
    Option.fold ~none:false ~some:(fun t -> t.lowers_accuracy) threat
  in
  policy.goals.guard_accuracy && lowers && state.mist_turns <= 0
  && within_opt ~bag state "guard-spec"

let guard_or_item policy ~bag state threat item why =
  if need_guard policy ~bag state threat then
    setup_choice "guard-spec"
      "Guard Spec: foe lowers accuracy and setup is pending"
  else setup_choice item why

let pick_setup policy ~bag state view threat =
  let cands = setup_candidates policy ~bag state view in
  match List.find_opt (fun (need, _, _) -> need) cands with
  | None -> None
  | Some (_, item, why) ->
      Some (guard_or_item policy ~bag state threat item why)

let budgeted_setup policy ~bag state view =
  match foe_of policy view with
  | Some t when t.phazes -> None
  | threat -> pick_setup policy ~bag state view threat

let avail_item ~bag state item =
  let b = Fight_budget.bag_count bag item in
  match Option.bind state.budget (fun bud -> Fight_budget.left bud item) with
  | Some n -> Int.min b n
  | None -> b

let setup_turns policy ~bag state view ~guard =
  let spa_t =
    Int.min
      (avail_item ~bag state "x-special")
      (Int.max 0 (spa_goal policy view - state.spa))
  in
  let acc_t =
    Int.min
      (avail_item ~bag state "x-accuracy")
      (Int.max 0 (accuracy_goal policy state - state.accuracy))
  in
  let spd_t =
    if
      policy.goals.outspeed
      && (not (outsped policy state view))
      && avail_item ~bag state "x-speed" > 0
    then 1
    else 0
  in
  Int.max 1 (spa_t + acc_t + spd_t + if guard then 1 else 0)

let reserve_med_ok ~bag ~budget view d reserve (item, heal_hp) =
  let gained = Float.min (view.max_hp -. view.hp) heal_hp in
  let after = view.hp +. gained in
  let whole = Float.is_infinite heal_hp in
  Fight_budget.within ~bag ~budget item
  && gained > 0.0
  && ((whole && after -. d.mean > view.hp) || after -. d.mean >= reserve)

let reserve_heal ~bag ~budget view d reserve =
  Option.map
    (fun (item, _) ->
      medicine_choice item
        (Printf.sprintf "%s: HP %.0f/%.0f under setup reserve %.0f" item view.hp
           view.max_hp reserve))
    (List.find_opt (reserve_med_ok ~bag ~budget view d reserve) medicines)

let reserve_fallback view reserve =
  let why =
    Printf.sprintf "attack: HP %.0f under setup reserve %.0f, no heal in budget"
      view.hp reserve
  in
  Attack { why }

let apply_setup_reserve policy ~bag state view d item planned =
  let turns = setup_turns policy ~bag state view ~guard:(item = "guard-spec") in
  let reserve =
    Float.min
      (view.max_hp *. reserve_cap_ratio)
      (d.normal_max +. (float_of_int (Int.max 0 (turns - 1)) *. d.mean))
  in
  if view.hp >= reserve then planned
  else
    Option.value
      (reserve_heal ~bag ~budget:state.budget view d reserve)
      ~default:(reserve_fallback view reserve)

let row_setup policy ~bag state view d =
  match budgeted_setup policy ~bag state view with
  | None -> Some (Attack { why = "attack: no setup left (or phazer)" })
  | Some (Use_item { item; _ } as planned) ->
      Some (apply_setup_reserve policy ~bag state view d item planned)
  | Some (Attack _ as a) -> Some a

let rec first_some = function
  | [] -> None
  | f :: rest -> ( match f () with Some _ as x -> x | None -> first_some rest)

let choose ?(same_menu = false) policy ~bag state view =
  let state =
    if state.mist_turns > 0 && not same_menu then
      { state with mist_turns = state.mist_turns - 1 }
    else state
  in
  let d = danger_of policy view in
  let rows =
    [
      (fun () -> row_escalate ~bag state view d);
      (fun () -> row_status_at_ko_risk ~bag view d);
      (fun () -> row_asleep ~bag view);
      (fun () -> row_status_cure ~bag view d);
      (fun () -> row_ko_risk policy ~bag state view d);
      (fun () -> row_surf_empty ~bag state view);
      (fun () -> row_setup policy ~bag state view d);
    ]
  in
  let dec =
    Option.value (first_some rows) ~default:(Attack { why = "attack" })
  in
  (state, dec)

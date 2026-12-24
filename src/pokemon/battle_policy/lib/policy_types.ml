type status =
  | Healthy
  | Asleep
  | Paralyzed
  | Poisoned
  | Burned
  | Poisoned_or_burned
  | Frozen

type foe_threat = {
  speed : int;
  likely : float;
  mean : float;
  max_hit : float;
  normal_max : float;
  lowers_accuracy : bool;
  explodes : bool;
  phazes : bool;
  charges : bool;
}

type setup_goals = {
  spa : int;
  accuracy : int;
  outspeed : bool;
  guard_accuracy : bool;
  torrent_power : bool;
  target_torrent : bool;
}

let make_setup_goals ?(spa = 0) ?(accuracy = 0) ?(outspeed = false)
    ?(guard_accuracy = false) ?(torrent_power = false) ?(target_torrent = false)
    () =
  { spa; accuracy; outspeed; guard_accuracy; torrent_power; target_torrent }

type policy = {
  goals : setup_goals;
  foes : foe_threat list;
  badge_speed_mult : float;
}

type view = {
  hp : float;
  max_hp : float;
  status : status;
  lead_speed : int;
  foe_index : int;
  foe_name : string;
  foe_fill : float;
  foe_charging : bool;
  sun_turns : int;
  surf_empty : bool;
}

type state = {
  spa : int;
  speed : int;
  accuracy : int;
  foe_evasion : int;
  mist_turns : int;
  medicine_streak : int;
  streak_foe : int;
  streak_fill : float;
  last_medicine : string option;
  budget : Fight_budget.t option;
}

type decision =
  | Use_item of { item : string; party_member : bool; why : string }
  | Attack of { why : string }

type danger = { mean : float; normal_max : float }

let max_stage = 6
let poison_divisor = 8.0
let torrent_divisor = 3.0
let torrent_mult = 1.5
let potion_hp = 20.0
let super_potion_hp = 50.0
let hyper_potion_hp = 200.0

let medicines =
  [
    ("potion", potion_hp);
    ("super-potion", super_potion_hp);
    ("hyper-potion", hyper_potion_hp);
    ("max-potion", Float.infinity);
    ("full-restore", Float.infinity);
  ]

let mk_threat ~speed ~likely ~mean ~max_hit ~normal_max ~lowers ~explodes
    ~phazes ~charges =
  {
    speed;
    likely = float_of_int likely;
    mean = float_of_int mean;
    max_hit = float_of_int max_hit;
    normal_max = float_of_int normal_max;
    lowers_accuracy = lowers <> 0;
    explodes = explodes <> 0;
    phazes = phazes <> 0;
    charges = charges <> 0;
  }

let foe_threat_of_ints = function
  | [ speed; likely; mean; max_hit; normal_max; lowers; explodes ] ->
      Some
        (mk_threat ~speed ~likely ~mean ~max_hit ~normal_max ~lowers ~explodes
           ~phazes:0 ~charges:0)
  | [ speed; likely; mean; max_hit; normal_max; lowers; explodes; phazes ] ->
      Some
        (mk_threat ~speed ~likely ~mean ~max_hit ~normal_max ~lowers ~explodes
           ~phazes ~charges:0)
  | [
      speed;
      likely;
      mean;
      max_hit;
      normal_max;
      lowers;
      explodes;
      phazes;
      charges;
    ] ->
      Some
        (mk_threat ~speed ~likely ~mean ~max_hit ~normal_max ~lowers ~explodes
           ~phazes ~charges)
  | _ -> None

let foe_of policy view = List.nth_opt policy.foes view.foe_index

let danger_of policy view =
  let residual =
    match view.status with
    | Poisoned | Poisoned_or_burned ->
        Float.floor (view.max_hp /. poison_divisor)
    | Healthy | Asleep | Paralyzed | Burned | Frozen -> 0.0
  in
  match foe_of policy view with
  | None -> { mean = residual; normal_max = residual }
  | Some t when t.charges && (not view.foe_charging) && view.sun_turns <= 0 ->
      { mean = residual; normal_max = residual }
  | Some t ->
      { mean = residual +. t.mean; normal_max = residual +. t.normal_max }

let stage_mult stage =
  if stage >= 0 then (2.0 +. float_of_int stage) /. 2.0
  else 2.0 /. (2.0 -. float_of_int stage)

let own_speed policy state view =
  let badged =
    Float.floor (float_of_int view.lead_speed *. policy.badge_speed_mult)
  in
  int_of_float (Float.floor (badged *. stage_mult state.speed))

let outsped policy state view =
  let own = own_speed policy state view in
  let rec check idx = function
    | [] -> true
    | (t : foe_threat) :: rest ->
        if idx < view.foe_index then check (idx + 1) rest
        else t.speed < own && check (idx + 1) rest
  in
  check 0 policy.foes

let spa_goal policy view =
  let target = policy.goals.spa in
  let torrent = view.hp *. torrent_divisor <= view.max_hp in
  let opening = view.foe_index = 0 && List.length policy.foes > 1 in
  let make_up =
    policy.goals.torrent_power || (policy.goals.target_torrent && opening)
  in
  if (not make_up) || torrent then target
  else
    let wanted = torrent_mult *. stage_mult target in
    let rec find s =
      if s >= max_stage then max_stage
      else if stage_mult s >= wanted then s
      else find (s + 1)
    in
    find target

let accuracy_goal policy state =
  Int.min max_stage (policy.goals.accuracy + Int.max 0 state.foe_evasion)

let cure_of = function
  | Healthy | Poisoned_or_burned -> None
  | Asleep -> Some "awakening"
  | Paralyzed -> Some "parlyz-heal"
  | Poisoned -> Some "antidote"
  | Burned -> Some "burn-heal"
  | Frozen -> Some "ice-heal"

let status_name = function
  | Healthy -> "ok"
  | Asleep -> "asleep"
  | Paralyzed -> "paralyzed"
  | Poisoned -> "poisoned"
  | Poisoned_or_burned -> "poisoned or burned"
  | Burned -> "burned"
  | Frozen -> "frozen"

let mist_duration = 5
let fill_eps = 0.01

let start ?budget () =
  {
    spa = 0;
    speed = 0;
    accuracy = 0;
    foe_evasion = 0;
    mist_turns = 0;
    medicine_streak = 0;
    streak_foe = -1;
    streak_fill = 1.0;
    last_medicine = None;
    budget;
  }

let apply_setup_boost state = function
  | "x-special" -> { state with spa = Int.min max_stage (state.spa + 1) }
  | "x-speed" -> { state with speed = Int.min max_stage (state.speed + 1) }
  | "x-accuracy" ->
      { state with accuracy = Int.min max_stage (state.accuracy + 1) }
  | "guard-spec" -> { state with mist_turns = mist_duration }
  | _ -> state

let is_setup_item = function
  | "x-special" | "x-speed" | "x-accuracy" | "guard-spec" -> true
  | _ -> false

let item_used state view item =
  let budget = Option.map (fun b -> Fight_budget.spend b item) state.budget in
  let state = { state with budget } in
  if is_setup_item item then
    apply_setup_boost
      { state with medicine_streak = 0; last_medicine = None }
      item
  else
    let same =
      state.streak_foe = view.foe_index
      && Float.abs (state.streak_fill -. view.foe_fill) <= fill_eps
    in
    {
      state with
      medicine_streak = (if same then state.medicine_streak + 1 else 1);
      streak_foe = view.foe_index;
      streak_fill = view.foe_fill;
      last_medicine = Some item;
    }

let attacked state = { state with medicine_streak = 0; last_medicine = None }

let state_line state view decision =
  let budget_s =
    Option.fold ~none:"none" ~some:Fight_budget.to_string state.budget
  in
  let reason =
    match decision with Use_item { why; _ } -> why | Attack { why } -> why
  in
  Printf.sprintf
    "HP %.0f/%.0f, foe %s %.0f%%, SpA +%d, Spe +%d, Acc +%d, budget %s; %s"
    view.hp view.max_hp view.foe_name (100.0 *. view.foe_fill) state.spa
    state.speed state.accuracy budget_s reason

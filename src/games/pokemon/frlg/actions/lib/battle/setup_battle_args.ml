open Battle_policy
module J = Json_field

let thunder_badge_mult = 1.1
let default_budget_cap = 99
let optimistic_bag_qty = 99

let default_bag =
  [
    ("potion", optimistic_bag_qty);
    ("super-potion", optimistic_bag_qty);
    ("hyper-potion", optimistic_bag_qty);
    ("max-potion", optimistic_bag_qty);
    ("full-restore", optimistic_bag_qty);
    ("full-heal", optimistic_bag_qty);
    ("awakening", optimistic_bag_qty);
    ("antidote", optimistic_bag_qty);
    ("parlyz-heal", optimistic_bag_qty);
    ("burn-heal", optimistic_bag_qty);
    ("ice-heal", optimistic_bag_qty);
    ("x-special", optimistic_bag_qty);
    ("x-speed", optimistic_bag_qty);
    ("x-accuracy", optimistic_bag_qty);
    ("guard-spec", optimistic_bag_qty);
    ("elixir", optimistic_bag_qty);
    ("max-elixir", optimistic_bag_qty);
  ]

let int_or ~default key args =
  match J.find key args with Some (`Int n) -> n | _ -> default

let bool_or ~default key args =
  match J.find key args with Some (`Bool b) -> b | _ -> default

let string_list key args =
  match J.find key args with
  | Some (`List xs) ->
      List.filter_map (function `String s -> Some s | _ -> None) xs
  | _ -> []

let int_list = function
  | `List xs -> List.filter_map (function `Int n -> Some n | _ -> None) xs
  | _ -> []

let decode_foe_threats args =
  match J.find "foe_threats" args with
  | Some (`List rows) ->
      List.filter_map
        (fun row -> Turn_policy.foe_threat_of_ints (int_list row))
        rows
  | _ -> []

let fallback_threat : Turn_policy.foe_threat =
  {
    speed = 90;
    likely = 45.0;
    mean = 35.0;
    max_hit = 70.0;
    normal_max = 55.0;
    lowers_accuracy = true;
    explodes = false;
    phazes = false;
    charges = false;
  }

let decode_policy ~foes args : Turn_policy.policy =
  let goals : Turn_policy.setup_goals =
    {
      spa = int_or ~default:0 "setup_spa" args;
      accuracy = int_or ~default:0 "setup_accuracy" args;
      outspeed = bool_or ~default:false "setup_outspeed" args;
      guard_accuracy = bool_or ~default:false "setup_guard_accuracy" args;
      torrent_power = bool_or ~default:false "setup_torrent_power" args;
      target_torrent = bool_or ~default:false "setup_target_torrent" args;
    }
  in
  let threats =
    match decode_foe_threats args with
    | [] -> List.map (fun _ -> fallback_threat) foes
    | ts -> ts
  in
  { goals; foes = threats; badge_speed_mult = thunder_badge_mult }

let make_budget ~full_restore ~elixir ~x_speed ~guard_spec =
  {
    Fight_budget.full_restore;
    x_special = default_budget_cap;
    x_speed;
    x_accuracy = default_budget_cap;
    guard_spec;
    elixir;
    hyper_potion = default_budget_cap;
    full_heal = default_budget_cap;
  }

let decode_budget args =
  let elixir = int_or ~default:default_budget_cap "max_elixirs" args in
  let x_speed = int_or ~default:default_budget_cap "max_x_speeds" args in
  let guard_spec = int_or ~default:default_budget_cap "max_guard_specs" args in
  match J.find "max_full_restores" args with
  | Some (`Int full_restore) ->
      Some (make_budget ~full_restore ~elixir ~x_speed ~guard_spec)
  | _ -> None

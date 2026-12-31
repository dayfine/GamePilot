type matchup = Immune | Half | Double

let half_tenths = 5
let double_tenths = 20

let tenths = function
  | Immune -> 0
  | Half -> half_tenths
  | Double -> double_tenths

(* gTypeEffectiveness, attacking type, defending type, effect. *)
let chart =
  [
    ("normal", "rock", Half);
    ("normal", "steel", Half);
    ("fire", "fire", Half);
    ("fire", "water", Half);
    ("fire", "grass", Double);
    ("fire", "ice", Double);
    ("fire", "bug", Double);
    ("fire", "rock", Half);
    ("fire", "dragon", Half);
    ("fire", "steel", Double);
    ("water", "fire", Double);
    ("water", "water", Half);
    ("water", "grass", Half);
    ("water", "ground", Double);
    ("water", "rock", Double);
    ("water", "dragon", Half);
    ("electric", "water", Double);
    ("electric", "electric", Half);
    ("electric", "grass", Half);
    ("electric", "ground", Immune);
    ("electric", "flying", Double);
    ("electric", "dragon", Half);
    ("grass", "fire", Half);
    ("grass", "water", Double);
    ("grass", "grass", Half);
    ("grass", "poison", Half);
    ("grass", "ground", Double);
    ("grass", "flying", Half);
    ("grass", "bug", Half);
    ("grass", "rock", Double);
    ("grass", "dragon", Half);
    ("grass", "steel", Half);
    ("ice", "water", Half);
    ("ice", "grass", Double);
    ("ice", "ice", Half);
    ("ice", "ground", Double);
    ("ice", "flying", Double);
    ("ice", "dragon", Double);
    ("ice", "steel", Half);
    ("ice", "fire", Half);
    ("fighting", "normal", Double);
    ("fighting", "ice", Double);
    ("fighting", "poison", Half);
    ("fighting", "flying", Half);
    ("fighting", "psychic", Half);
    ("fighting", "bug", Half);
    ("fighting", "rock", Double);
    ("fighting", "dark", Double);
    ("fighting", "steel", Double);
    ("poison", "grass", Double);
    ("poison", "poison", Half);
    ("poison", "ground", Half);
    ("poison", "rock", Half);
    ("poison", "ghost", Half);
    ("poison", "steel", Immune);
    ("ground", "fire", Double);
    ("ground", "electric", Double);
    ("ground", "grass", Half);
    ("ground", "poison", Double);
    ("ground", "flying", Immune);
    ("ground", "bug", Half);
    ("ground", "rock", Double);
    ("ground", "steel", Double);
    ("flying", "electric", Half);
    ("flying", "grass", Double);
    ("flying", "fighting", Double);
    ("flying", "bug", Double);
    ("flying", "rock", Half);
    ("flying", "steel", Half);
    ("psychic", "fighting", Double);
    ("psychic", "poison", Double);
    ("psychic", "psychic", Half);
    ("psychic", "dark", Immune);
    ("psychic", "steel", Half);
    ("bug", "fire", Half);
    ("bug", "grass", Double);
    ("bug", "fighting", Half);
    ("bug", "poison", Half);
    ("bug", "flying", Half);
    ("bug", "psychic", Double);
    ("bug", "ghost", Half);
    ("bug", "dark", Double);
    ("bug", "steel", Half);
    ("rock", "fire", Double);
    ("rock", "ice", Double);
    ("rock", "fighting", Half);
    ("rock", "ground", Half);
    ("rock", "flying", Double);
    ("rock", "bug", Double);
    ("rock", "steel", Half);
    ("ghost", "normal", Immune);
    ("ghost", "psychic", Double);
    ("ghost", "dark", Half);
    ("ghost", "steel", Half);
    ("ghost", "ghost", Double);
    ("dragon", "dragon", Double);
    ("dragon", "steel", Half);
    ("dark", "fighting", Half);
    ("dark", "psychic", Double);
    ("dark", "ghost", Double);
    ("dark", "dark", Half);
    ("dark", "steel", Half);
    ("steel", "fire", Half);
    ("steel", "water", Half);
    ("steel", "electric", Half);
    ("steel", "ice", Double);
    ("steel", "rock", Double);
    ("steel", "steel", Half);
    ("normal", "ghost", Immune);
    ("fighting", "ghost", Immune);
  ]

let matchups ~move_type ~defender =
  let defender = List.sort_uniq compare defender in
  List.filter_map
    (fun (atk, def, matchup) ->
      if atk = move_type && List.mem def defender then Some matchup else None)
    chart

let tenths_scale = 10.0

let multiplier ~move_type ~defender =
  List.fold_left
    (fun acc m -> acc *. (float_of_int (tenths m) /. tenths_scale))
    1.0
    (matchups ~move_type ~defender)

let physical_types =
  [
    "normal";
    "fighting";
    "flying";
    "poison";
    "ground";
    "rock";
    "bug";
    "ghost";
    "steel";
  ]

let is_physical t = List.mem t physical_types

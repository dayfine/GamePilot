type hit = {
  level : int;
  attack : int;
  defense : int;
  power : int;
  physical : bool;
  stab : bool;
  matchups : Type_chart.matchup list;
}

let percent = 100
let badge_percent = 110
let badge_boost stat = badge_percent * stat / percent
let lowest_roll = 85
let highest_roll = percent
let tenths = 10
let stab_tenths = 15
let crit_factor = 2
let level_divisor = 5
let base_divisor = 50
let base_bonus = 2

(* sCriticalHitChance's first two stages: 1 in 16, 1 in 8. *)
let crit_odds = 16
let high_crit_odds = 8

let crit_chance ~high_critical =
  1.0 /. float_of_int (if high_critical then high_crit_odds else crit_odds)

(* CalculateBaseDamage without the items, abilities, screens and weather. *)
let base h =
  let level_factor = (2 * h.level / level_divisor) + 2 in
  let d = h.attack * h.power * level_factor / h.defense / base_divisor in
  (if h.physical && d = 0 then 1 else d) + base_bonus

(* ModulateDmgByType: never below 1 but for an immunity. *)
let by_type d matchup =
  let m = Type_chart.tenths matchup in
  let d = d * m / tenths in
  if d = 0 && m <> 0 then 1 else d

let by_roll d roll = if d = 0 then 0 else Int.max 1 (d * roll / percent)

let damage h ~crit ~roll =
  let d = base h * if crit then crit_factor else 1 in
  let d = if h.stab then d * stab_tenths / tenths else d in
  by_roll (List.fold_left by_type d h.matchups) roll

let range h =
  ( damage h ~crit:false ~roll:lowest_roll,
    damage h ~crit:true ~roll:highest_roll )

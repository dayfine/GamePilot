type status = No_status | Asleep_or_frozen | Poisoned_burned_or_paralysed

let plain_ball = 10
let great_ball = 15
let ultra_ball = 20

let ball_multiplier = function
  | "poke-ball" | "luxury-ball" | "premier-ball" -> Some plain_ball
  | "great-ball" | "safari-ball" -> Some great_ball
  | "ultra-ball" -> Some ultra_ball
  | _ -> None

let tenths = 10

let hp_term ~catch_rate ~ball ~hp ~max_hp =
  catch_rate * ball / tenths * ((3 * max_hp) - (2 * hp)) / (3 * max_hp)

let sleep_factor = 2
let status_tenths = 15

let with_status odds = function
  | No_status -> odds
  | Asleep_or_frozen -> odds * sleep_factor
  | Poisoned_burned_or_paralysed -> odds * status_tenths / tenths

let odds ~catch_rate ~ball ~hp ~max_hp status =
  with_status (hp_term ~catch_rate ~ball ~hp ~max_hp) status

(* The GBA BIOS's Sqrt: the integer square root, rounded down. *)
let isqrt n =
  let rec down r = if r * r > n then down (r - 1) else r in
  let rec up r = if (r + 1) * (r + 1) <= n then up (r + 1) else r in
  let guess = int_of_float (Float.sqrt (float_of_int n)) in
  up (down guess)

let sure_odds = 254
let shake_scale = 16711680
let shake_top = 1048560

let shake_threshold odds =
  if odds > sure_odds then None
  else Some (shake_top / isqrt (isqrt (shake_scale / odds)))

let random_range = 65536.0
let shakes = 4

let probability ~catch_rate ~ball ~hp ~max_hp status =
  let odds = odds ~catch_rate ~ball ~hp ~max_hp status in
  if odds <= 0 then 0.0
  else
    match shake_threshold odds with
    | None -> 1.0
    | Some shake ->
        Float.pow (float_of_int shake /. random_range) (float_of_int shakes)

(* The term only falls as HP rises: the highest HP still at the 1 HP term. *)
let best_hp ~catch_rate ~ball ~max_hp =
  let term hp = hp_term ~catch_rate ~ball ~hp ~max_hp in
  let best = term 1 in
  let rec climb hp =
    if hp < max_hp && term (hp + 1) = best then climb (hp + 1) else hp
  in
  climb 1

let best_hp_ratio ~catch_rate ~ball ~max_hp =
  float_of_int (best_hp ~catch_rate ~ball ~max_hp) /. float_of_int max_hp

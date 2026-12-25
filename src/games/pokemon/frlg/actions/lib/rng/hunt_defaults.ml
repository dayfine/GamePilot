type kind =
  | Grass_or_surf
  | Fishing
  | Safari
  | Gift
  | Static
  | Roaming
  | Egg_held
  | Egg_pickup

type t = { tries : int; seconds_per_try : int; allowance_s : int }

(* The budgets are from the time between tries in Switch run records, set above
   the mean and not at the slowest: slow and fast tries even out over a hunt. *)
let of_kind = function
  (* Mean 164 s over some 800 tries; the last try and its catch, up to 660 s. *)
  | Grass_or_surf -> { tries = 25; seconds_per_try = 200; allowance_s = 900 }
  (* Mean 240 s over some 140 tries; the last try and its catch, 1094 s. *)
  | Fishing -> { tries = 25; seconds_per_try = 300; allowance_s = 1200 }
  (* Mean 186 s over some 210 tries; the last try and its catch, 608 s. *)
  | Safari -> { tries = 25; seconds_per_try = 230; allowance_s = 900 }
  (* Mean 92 s over some 590 prize and starter tries; the last one, 199 s. *)
  | Gift -> { tries = 25; seconds_per_try = 105; allowance_s = 300 }
  (* 129 to 140 s over 30 Moltres and Mewtwo tries. The allowance is a
     legendary's catch, which can take an hour of balls. *)
  | Static -> { tries = 25; seconds_per_try = 150; allowance_s = 3600 }
  (* Median 730 s over 34 tries, each with the ferry, a Fly and the search. *)
  | Roaming -> { tries = 20; seconds_per_try = 900; allowance_s = 900 }
  (* 86 s a reset in one long run; the allowance is its test eggs' hatches. *)
  | Egg_held -> { tries = 99; seconds_per_try = 100; allowance_s = 2700 }
  (* 606 s a try in one run of 20, nearly all of it the hatch on the bike. *)
  | Egg_pickup -> { tries = 20; seconds_per_try = 650; allowance_s = 1500 }

let time_limit_s kind ~tries =
  let d = of_kind kind in
  d.allowance_s + (tries * d.seconds_per_try)

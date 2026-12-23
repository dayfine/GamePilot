(* The egg target likeliest to hatch shiny under a timing spread. *)

module Int_map = Map.Make (Int)

let default_spread = 2.8

(* A shiny advance further than this many spreads from the aim adds under 1%
   of the chance. *)
let reach_spreads = 3.
let reach ~spread = Float.to_int (Float.ceil (reach_spreads *. spread))
let half_advance = 0.5

(* The normal distribution's share below [x]. *)
let below ~spread x =
  half_advance *. (1. +. Float.erf (x /. (spread *. Float.sqrt 2.)))

(* Landings [off] advances from the aim, rounded to a whole advance. *)
let share ~spread off =
  let x = float_of_int (abs off) in
  below ~spread (x +. half_advance) -. below ~spread (x -. half_advance)

let chance_at ~spread aim shiny =
  List.fold_left (fun sum a -> sum +. share ~spread (a - aim)) 0. shiny

let chance ~spread (t : Egg_target.t) =
  chance_at ~spread t.pickup.advance t.shiny_advances

(* Chances equal to a millionth tie, so that the sooner target wins. *)
let million = 1_000_000.
let millionths c = Float.to_int (Float.round (c *. million))

(* Every pickup state by the PID high half it makes, as ((seed's place, seed),
   advance). *)
let pickups_by_high range =
  Egg_target.fold_states range
    (fun acc ~seed_index (st : Rng_state.t) ->
      let entry = ((seed_index, st.seed), st.advance) in
      let add old = Some (entry :: Option.value ~default:[] old) in
      Int_map.update (Egg_target.high_half st.s0) add acc)
    Int_map.empty

(* An aim worth its chance: first in the order [find] documents is least. *)
type scored = {
  rank : int * int * int * int * int;
  held : Rng_state.t;
  pickup_seed : int;
  aim : int;
  shiny : int list;
}

(* The aims from one shiny advance to the last other in reach. *)
let aims_from ~reach advances first =
  let last =
    List.fold_left
      (fun last a -> if a > last && a - first <= reach then a else last)
      first advances
  in
  List.init (last - first + 1) (( + ) first)

let score ~spread ~held_index (held : Rng_state.t) (pickup_index, pickup_seed)
    advances aim =
  let reach = reach ~spread in
  let shiny = List.filter (fun a -> abs (a - aim) <= reach) advances in
  let rank =
    ( -millionths (chance_at ~spread aim shiny),
      held.advance + aim,
      held.advance,
      held_index,
      pickup_index )
  in
  { rank; held; pickup_seed; aim; shiny }

let better best next =
  match best with
  | Some b when compare b.rank next.rank <= 0 -> best
  | _ -> Some next

let add_to_seed by_seed (seed, advance) =
  match by_seed with
  | (key, advances) :: rest when key = seed ->
      (key, advances @ [ advance ]) :: rest
  | _ -> (seed, [ advance ]) :: by_seed

(* The shiny advances of each pickup seed, rising, for one held state's PID
   half. *)
let shiny_by_seed ~tid_xor_sid pickups held =
  let states high = Option.value ~default:[] (Int_map.find_opt high pickups) in
  Egg_target.shiny_highs ~tid_xor_sid (Egg_search.held_pid_low held)
  |> List.concat_map states |> List.sort_uniq compare
  |> List.fold_left add_to_seed []

let held_best ~spread ~tid_xor_sid pickups best ~held_index held =
  let reach = reach ~spread in
  shiny_by_seed ~tid_xor_sid pickups held
  |> List.concat_map (fun (seed, advances) ->
         List.concat_map (aims_from ~reach advances) advances
         |> List.map (score ~spread ~held_index held seed advances))
  |> List.fold_left better best

let target_of ~tid_xor_sid s =
  Egg_target.make ~tid_xor_sid ~shiny_advances:s.shiny s.held
    (Rng_state.of_seed ~seed:s.pickup_seed ~advance:s.aim Any)

let find ?(spread = default_spread) compatibility ~tid_xor_sid ~held ~pickup =
  let pickups = pickups_by_high pickup in
  Egg_target.fold_states held
    (fun best ~seed_index st ->
      if Egg_search.egg_held compatibility st then
        held_best ~spread ~tid_xor_sid pickups best ~held_index:seed_index st
      else best)
    None
  |> Option.map (target_of ~tid_xor_sid)

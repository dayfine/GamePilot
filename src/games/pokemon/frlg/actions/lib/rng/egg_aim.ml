(* GamePilot's own: the egg target a plan aims at, single or pair. *)

module J = Json_field
module R = Frlg_rng

type ranges = {
  held_seed : int;
  held_advances : int * int;
  pickup_seeds : int list;
  pickup_advances : int * int;
}

type t = { choice : R.Egg_target.aim; pair : ranges }

let ( let* ) = Result.bind

(* The fork's minimums are 500 and 700 total advances; these leave room for
   the presses' fixed durations on the Switch. *)
let held_min = 600
let held_max = 4000
let pickup_min = 2000
let pickup_max = 6000
let held_advances = (held_min, held_max)
let pickup_advances = (pickup_min, pickup_max)

(* The pickup seed the Switch is calibrated on, and its neighbours in the
   Switch's FireRed table. *)
let calibrated_seed = 0x9177
let seed_before = 0x4AA3
let seed_after = 0x4D22

let pair_ranges =
  {
    held_seed = 0x2EC0;
    held_advances;
    pickup_seeds = [ seed_before; calibrated_seed; seed_after ];
    pickup_advances;
  }

let default_choice = R.Egg_target.Pair
let single = { choice = R.Egg_target.Single; pair = pair_ranges }

let advances ~where key o =
  let* v = J.list_opt ~where key o in
  match v with
  | Some [ `Int low; `Int high ] when 0 <= low && low <= high -> Ok (low, high)
  | _ -> J.error "%s%s is not [min, max]" where key

let seed ~where key text =
  Egg_seed_pin.of_hex text
  |> Result.map_error (fun e -> Printf.sprintf "%s%s %s" where key e)

let rec all f = function
  | [] -> Ok []
  | x :: rest ->
      let* y = f x in
      let* ys = all f rest in
      Ok (y :: ys)

let ranges ~where o =
  let* held_text = J.string ~where "held_seed" o in
  let* held_seed = seed ~where "held_seed" held_text in
  let* held_advances = advances ~where "held_advances" o in
  let* seeds = J.list_opt ~where "pickup_seeds" o in
  let* texts =
    J.strings (where ^ "pickup_seeds") (`List (Option.value ~default:[] seeds))
  in
  let* pickup_seeds = all (seed ~where "pickup_seeds") texts in
  let* pickup_advances = advances ~where "pickup_advances" o in
  Ok { held_seed; held_advances; pickup_seeds; pickup_advances }

let choice ~options ~where =
  match Run_options.find options "aim" with
  | None -> Ok default_choice
  | Some name -> Result.map_error (( ^ ) where) (R.Egg_target.aim_of_name name)

let decode ~options ~where ~timed args =
  if not timed then Ok single
  else
    let* choice = choice ~options ~where in
    let* o = J.object_opt ~where "pair" args in
    match o with
    | None -> Ok { choice; pair = pair_ranges }
    | Some o ->
        let* pair = ranges ~where:(where ^ "pair.") o in
        Ok { choice; pair }

let find_single compatibility ~tid_xor_sid ~seeds ~held ~pickup =
  let none =
    Printf.sprintf "no shiny egg at held %d..%d, pickup %d..%d"
      (fst (snd held))
      (snd (snd held))
      (fst (snd pickup))
      (snd (snd pickup))
  in
  let* held = Egg_seed_pin.range ~seeds (fst held) (snd held) in
  let* pickup = Egg_seed_pin.range ~seeds (fst pickup) (snd pickup) in
  R.Egg_target.find compatibility ~tid_xor_sid ~held ~pickup
  |> Option.to_result ~none

let pair_range ~seeds pins (min_advance, max_advance) :
    (R.Egg_search.range, string) result =
  let* _ =
    all
      (fun s -> Egg_seed_pin.range ~seeds (Some s) (min_advance, max_advance))
      pins
  in
  Ok { R.Egg_search.seeds = pins; min_advance; max_advance }

(* A pinned held seed, or a held range of one advance, is the frame a save
   holds: it stays. An error when the table lacks a seed. *)
let find_pair r compatibility ~tid_xor_sid ~seeds
    ~held:(pinned_seed, (first, last)) =
  let held_seed = Option.value pinned_seed ~default:r.held_seed in
  let held_advances = if first = last then (first, last) else r.held_advances in
  let* held = pair_range ~seeds [ held_seed ] held_advances in
  let* pickup = pair_range ~seeds r.pickup_seeds r.pickup_advances in
  Ok (R.Egg_shiny_pair.find compatibility ~tid_xor_sid ~held ~pickup)

let find t compatibility ~tid_xor_sid ~seeds ~held ~pickup =
  let single () = find_single compatibility ~tid_xor_sid ~seeds ~held ~pickup in
  match t.choice with
  | Single -> single ()
  | Pair -> (
      match find_pair t.pair compatibility ~tid_xor_sid ~seeds ~held with
      | Ok (Some egg) -> Ok egg
      | Ok None | Error _ -> single ())

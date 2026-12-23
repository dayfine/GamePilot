(* GamePilot's own: the egg target a plan aims at, single or pair. *)

module J = Json_field
module R = Frlg_rng

type ranges = {
  held_seed : int;
  held_advances : int * int;
  pickup_seeds : int list;
  pickup_advances : int * int;
}

type t = { choice : R.Egg_target.aim; pair : ranges option }

let ( let* ) = Result.bind
let single = { choice = R.Egg_target.Single; pair = None }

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
  | None -> Ok R.Egg_target.Single
  | Some name -> Result.map_error (( ^ ) where) (R.Egg_target.aim_of_name name)

let decode ~options ~where ~timed args =
  if not timed then Ok single
  else
    let* choice = choice ~options ~where in
    let* o = J.object_opt ~where "pair" args in
    match o with
    | None -> Ok { choice; pair = None }
    | Some o ->
        let* pair = ranges ~where:(where ^ "pair.") o in
        Ok { choice; pair = Some pair }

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

(* A pinned held seed, or a held range of one advance, is the frame a save
   holds: it stays. When the ranges hold no shiny egg for it, [find] falls back
   to the single search. *)
let pair_range ~seeds pins (min_advance, max_advance) :
    (R.Egg_search.range, string) result =
  let* _ =
    all
      (fun s -> Egg_seed_pin.range ~seeds (Some s) (min_advance, max_advance))
      pins
  in
  Ok { R.Egg_search.seeds = pins; min_advance; max_advance }

let find_pair r compatibility ~tid_xor_sid ~seeds
    ~held:(pinned_seed, (first, last)) =
  let held_seed = Option.value pinned_seed ~default:r.held_seed in
  let held_advances = if first = last then (first, last) else r.held_advances in
  let* held = pair_range ~seeds [ held_seed ] held_advances in
  let* pickup = pair_range ~seeds r.pickup_seeds r.pickup_advances in
  Ok (R.Egg_shiny_pair.find compatibility ~tid_xor_sid ~held ~pickup)

let find t compatibility ~tid_xor_sid ~seeds ~held ~pickup =
  let single () = find_single compatibility ~tid_xor_sid ~seeds ~held ~pickup in
  match (t.choice, t.pair) with
  | Single, _ -> single ()
  | Pair, None -> Error "aim is pair, but the plan has no pair ranges"
  | Pair, Some r -> (
      let* found = find_pair r compatibility ~tid_xor_sid ~seeds ~held in
      match found with Some egg -> Ok egg | None -> single ())

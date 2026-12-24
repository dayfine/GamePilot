module R = Frlg_rng
module Refine = Frlg_rng.Rng_miss_refine

let ivs_text
    ({ hp; attack; defense; spatk; spdef; speed } : R.Pokemon_generation.ivs) =
  Printf.sprintf "%d/%d/%d/%d/%d/%d" hp attack defense spatk spdef speed

let method_text : R.Rng_state.rng_method -> string = function
  | Method1 -> "Method 1"
  | Method2 -> "Method 2"
  | Method3 -> "Method 3"
  | Method4 -> "Method 4"
  | Any -> "any method"

let origin_text (o : Refine.origin) =
  let nature = R.Base_stats.nature_name o.pokemon.nature in
  Printf.sprintf
    "seed %04X, advance %d, %s: PID %08X, %s, IVs %s (HP/Atk/Def/SpA/SpD/Spe)"
    o.hit.seed o.hit.advance (method_text o.rng_method) o.pokemon.pid
    (Option.value nature ~default:"nature unknown")
    (ivs_text o.pokemon.ivs)

let same_ivs (first : Refine.origin) rest =
  List.for_all
    (fun (o : Refine.origin) -> o.pokemon.ivs = first.pokemon.ivs)
    rest

let candidates ~species first rest =
  let all = first :: rest in
  let n = List.length all in
  let certain =
    if same_ivs first rest then "all with the same IVs"
    else "its IVs are NOT certain"
  in
  let line i o =
    Printf.sprintf "candidate %d/%d: %s." (i + 1) n (origin_text o)
  in
  Printf.sprintf "the caught %s has %d candidates, %s:" species n certain
  :: List.mapi line all

let unknown =
  Printf.sprintf
    "the caught %s matches no seed and advance near the target: its IVs are \
     not known."

let known species o =
  Printf.sprintf "the caught %s was generated from %s." species (origin_text o)

let describe ~species : Refine.origin list -> string list = function
  | [] -> [ unknown species ]
  | [ o ] -> [ known species o ]
  | first :: rest -> candidates ~species first rest

let report ~log ~label ~species search obs hits =
  Rng_miss_searcher.origins search obs hits
  |> describe ~species
  |> List.iter (fun line -> log (label ^ ": " ^ line))

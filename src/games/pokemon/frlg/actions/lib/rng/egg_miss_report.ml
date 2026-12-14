(* GamePilot's own: a hatched egg's reading and its miss search, logged. *)

module R = Frlg_rng
module S = R.Egg_miss_search

let seed_rows = 3
let held_radius = 64
let pickup_radius = 128
let hits_logged = 5

let first_row seeds seed =
  let rec go i =
    if i >= Array.length seeds then None
    else if seeds.(i) = seed then Some i
    else go (i + 1)
  in
  go 0

(* The distinct seeds of the rows around [row]. *)
let rows_around seeds row =
  let low = max 0 (row - seed_rows) in
  let high = min (Array.length seeds - 1) (row + seed_rows) in
  List.sort_uniq compare (List.init (high - low + 1) (fun k -> seeds.(low + k)))

let near_seeds seeds seed =
  match first_row seeds seed with
  | None -> [ seed ]
  | Some row -> seed :: List.filter (( <> ) seed) (rows_around seeds row)

let window ~seeds ~radius (st : R.Rng_state.t) : S.window =
  {
    seeds = near_seeds seeds st.seed;
    target_seed = st.seed;
    target_advance = st.advance;
    radius;
  }

let windows ~seeds (t : R.Egg_target.t) =
  ( window ~seeds ~radius:held_radius t.held,
    window ~seeds ~radius:pickup_radius t.pickup )

let ranges (entry : R.Base_stats.entry option)
    (obs : R.Rng_miss_search.observation) =
  match (entry, obs.nature, obs.stats) with
  | Some e, Some nature, Some stats ->
      let r =
        R.Stat_iv_ranges.of_stats ~base:e.base ~nature ~level:obs.level stats
      in
      Printf.sprintf "; IVs %s" (R.Stat_iv_ranges.format r)
  | _ -> ""

let describe entry ~species obs =
  Printf.sprintf "Hatched %s: %s%s" species
    (R.Rng_miss_search.format_observation obs)
    (ranges entry obs)

let base_stats species =
  match R.Base_stats.load () with
  | Error _ -> None
  | Ok db -> R.Base_stats.find db species

let search ~log (plan : Egg_rng_plan.plan) (target : Egg_rng_plan.target) entry
    obs =
  match
    Wild_rng_plan.seed_column_of ~seeds:plan.seeds ~seed_shift:plan.seed_shift
  with
  | Error e -> log ("Egg miss: no seed table: " ^ e)
  | Ok (_, seeds) ->
      let held, pickup = windows ~seeds target.egg in
      let hits =
        S.search ~base_stats:entry ~compatibility:plan.compatibility
          ~tid:plan.tid ~sid:plan.sid ~held ~pickup obs
      in
      log (S.report hits);
      List.iteri
        (fun k h -> if k < hits_logged then log ("  " ^ S.format_hit h))
        hits

let log_hatched ~log ?timed (miss : Rng_miss_calibration.summary_miss) =
  let species = Option.value ~default:"?" miss.species in
  let entry = base_stats species in
  log (describe entry ~species miss.observation);
  match (timed, entry) with
  | None, _ -> log "Egg miss: untimed hatch, no target to search."
  | Some _, None -> log ("Egg miss: no base stats for " ^ species ^ ".")
  | Some (plan, target), Some entry ->
      search ~log plan target entry miss.observation

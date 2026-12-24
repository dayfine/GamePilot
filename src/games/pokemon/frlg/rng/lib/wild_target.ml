(* The shiny wild target a seed table offers at the least expected time (new:
   see the .mli). *)

type t = {
  seed : int;
  table_delay_ms : int;
  advance : int;
  encounter : Wild_encounter.result;
  timings : Rng_timings.t;
}

let total_ms t = Rng_timings.total_delay_ms t.timings

let wanted ~species ~tid_xor_sid (e : Wild_encounter.result) =
  Wild_encounter.species_matches ~observed:species ~candidate:e.species
  && Pokemon_generation.shiny_type_of_pid e.pokemon.pid ~tid_xor_sid <> Normal

let timing ~fishing ~safari_route_ms =
  match (fishing, safari_route_ms) with
  | true, _ -> Rng_timings.super_rod
  | false, Some route_ms -> Rng_timings.safari_sweet_scent ~route_ms
  | false, None -> Rng_timings.sweet_scent

let timed model calibrations ~timing ~table_delay_ms ~seed (state : Rng_state.t)
    encounter =
  timing model ~seed_delay_ms:table_delay_ms ~advances:state.advance
    ~use_teachy_tv:false calibrations
  |> Result.to_option
  |> Option.map (fun timings ->
         { seed; table_delay_ms; advance = state.advance; encounter; timings })

let excluded ~exclude_targets ~seed ~advance =
  List.exists (fun (s, a) -> s = seed && a = advance) exclude_targets

(* One seed's wanted advances whose timings pass, soonest first. *)
let row_hits model calibrations ~super_rod ~timing ~advance_parity slots
    ~species ~tid_xor_sid ~max_advance ~table_delay_ms ~seed ~min_advance =
  let hit (state : Rng_state.t) =
    let e = Wild_encounter.pokemon_of_state state slots ~super_rod in
    if
      Landing_parity.accepts advance_parity state.advance
      && wanted ~species ~tid_xor_sid e
    then timed model calibrations ~timing ~table_delay_ms ~seed state e
    else None
  in
  let rec walk (state : Rng_state.t) hits =
    if state.advance > max_advance then List.rev hits
    else walk (Rng_state.next state) (Option.to_list (hit state) @ hits)
  in
  walk (Rng_state.of_seed ~seed ~advance:min_advance Method1) []

(* Unown has no nature roll, so starts two advances apart redraw their way to
   one PID: a run. It has holes where the start rolls another form's slot. *)
let same_run slots a b =
  Wild_encounter.unown_form_of_slot slots.(a.encounter.slot) <> None
  && a.encounter.pokemon.pid = b.encounter.pokemon.pid

(* One seed's hits by run; any other species' hits stand alone. *)
let rec runs slots = function
  | [] -> []
  | first :: rest ->
      let same, others = List.partition (same_run slots first) rest in
      (first :: same) :: runs slots others

(* How far off, in advances, a landing ordinarily is where no miss has named the
   advance: what one map's Sweet Scent wait differs from another's
   ({!Location_calibration}). *)
let landing_error_advances = 11.0

(* An attempt's time besides its waits: the reset, the battle, and the miss's
   catch and Summary. *)
let attempt_overhead_ms = 100_000

(* The chance of landing on [run] when aiming at [aim], against 1 for a hit that
   stands alone: normal errors around the aim. *)
let chance run aim =
  let share hit =
    let z =
      float_of_int (hit.advance - aim.advance) /. landing_error_advances
    in
    exp (-.(z *. z) /. 2.0)
  in
  List.fold_left (fun sum hit -> sum +. share hit) 0.0 run

(* An attempt's time over its chance: what a hit costs. *)
let expected_ms run aim =
  float_of_int (total_ms aim + attempt_overhead_ms) /. chance run aim

type choice = { target : t; cost : float }

(* A run's middle hit, and its cost. *)
let choice_of_run run =
  List.nth_opt run ((List.length run - 1) / 2)
  |> Option.map (fun target -> { target; cost = expected_ms run target })

let cheaper a b =
  match (a, b) with
  | None, x | x, None -> x
  | Some x, Some y -> if y.cost < x.cost then b else a

(* An excluded target takes its run with it: a neighbour is the same aim. *)
let best_choice ~exclude_targets slots hits =
  let tried hit =
    excluded ~exclude_targets ~seed:hit.seed ~advance:hit.advance
  in
  runs slots hits
  |> List.filter (fun run -> not (List.exists tried run))
  |> List.fold_left (fun best run -> cheaper best (choice_of_run run)) None

let find ?(calibrations = Rng_timings.no_calibrations) ?(super_rod = false)
    ?(fishing = super_rod) ?safari_route_ms ?(exclude_targets = [])
    ?advance_parity ?(min_delay_ms = 0) model ~delays ~seeds slots ~species
    ~tid_xor_sid ~min_advance ~max_advance =
  let timing = timing ~fishing ~safari_route_ms in
  let row i =
    if delays.(i) < min_delay_ms then None
    else
      row_hits model calibrations ~super_rod ~timing ~advance_parity slots
        ~species ~tid_xor_sid ~max_advance ~table_delay_ms:delays.(i)
        ~seed:seeds.(i) ~min_advance
      |> best_choice ~exclude_targets slots
  in
  let rows = min (Array.length delays) (Array.length seeds) in
  List.fold_left
    (fun best i -> cheaper best (row i))
    None (List.init rows Fun.id)
  |> Option.map (fun choice -> choice.target)

let describe t =
  Printf.sprintf "seed %04X at %d ms, advance %d: %s Lv %d, nature %d, PID %08X"
    t.seed t.table_delay_ms t.advance t.encounter.species t.encounter.level
    t.encounter.pokemon.nature t.encounter.pokemon.pid

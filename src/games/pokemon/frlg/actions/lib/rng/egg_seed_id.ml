(* Port of EggRng::reset_and_check_seed's seed half (PokemonFRLG_EggRng.cpp),
   catch_wild_for_seed_id and refine_calibration_with_rare_candy
   (PokemonFRLG_RngLoopRoutines.cpp). *)

(* Differs: the wait before Sweet Scent cycles the fork's 21 random waits
   (Wild_rng_steps.fishing_rng_wait_ms); GamePilot's catch (Spore, then
   balls); a shiny shows by the battle intro or the Summary star; candied
   hits are narrowed (Rng_miss_searcher.refine), not searched afresh; the
   wild history is the caller's, fed once from the last hits; advances per
   frame come from the frame model (2 on the Switch, as the fork). A missed
   Surf question or a Sweet Scent with no battle resets and tries again, where
   the fork goes on to fail its battle and stops the program. *)

module MS = Frlg_rng.Rng_miss_search
module T = Frlg_rng.Rng_timings

type reading = { species : string option; observation : MS.observation }

type catch_end =
  | Caught of { slot : int; reading : reading }
  | Shiny_wild
  | No_battle
  | Not_caught of string

type game_steps = {
  walk_to_pond : unit -> bool;
  rng_wait : unit -> unit;
  sweet_scent : unit -> bool;
  elapsed_ms : unit -> float;
  catch : unit -> catch_end;
  use_rare_candy : species:string -> slot:int -> bool;
  read_again : species:string -> slot:int -> MS.observation option;
  log : string -> unit;
}

type search = {
  hits : species:string -> estimate:int -> MS.observation -> MS.hit list;
  narrow : species:string -> MS.observation -> MS.hit list -> MS.hit list;
}

type outcome =
  | Seed of { seed : int; hits : Frlg_rng.Rng_calibration_history.state list }
  | Shiny
  | Retry of string
  | No_match

let wild_advances_radius = 4096

(* get_wild_search_results' four tries: the radius times 1, 2, 4 and 8. *)
let max_advances_radius = wild_advances_radius lsl 3
let seed_radius = 5

let advances_estimate (m : T.frame_model) ~advances ~elapsed_ms =
  advances
  + int_of_float
      (m.ingame_advances_per_frame *. elapsed_ms /. m.frame_duration_ms)

let same_seeds = function
  | [] | [ _ ] -> true
  | (first : MS.hit) :: rest ->
      List.for_all (fun (h : MS.hit) -> h.seed = first.seed) rest

(* refine_calibration_with_rare_candy, finished when the hits agree on a seed
   (the egg's result_determined), when none are left, or when a candy or its
   reading failed. *)
let rec refine g s ~species ~slot ~candies hits =
  if candies <= 0 || hits = [] || same_seeds hits then hits
  else if not (g.use_rare_candy ~species ~slot) then (
    g.log "Failed to use Rare Candy.";
    hits)
  else
    match g.read_again ~species ~slot with
    | None ->
        g.log "The Summary after the Rare Candy did not read.";
        hits
    | Some obs ->
        refine g s ~species ~slot ~candies:(candies - 1)
          (s.narrow ~species obs hits)

let state_of (h : MS.hit) =
  { Frlg_rng.Rng_calibration_history.seed = h.seed; advance = h.advance }

let decide g = function
  | [] ->
      g.log "No Wild RNG matches found. Resetting...";
      No_match
  | (h : MS.hit) :: _ as hits ->
      g.log "Wild RNG search finished.";
      Seed { seed = h.seed; hits = List.map state_of hits }

let search_and_refine g s ~estimate ~max_rare_candies ~slot ~species obs =
  let hits = s.hits ~species ~estimate obs in
  g.log (Printf.sprintf "Number of search hits: %d" (List.length hits));
  decide g (refine g s ~species ~slot ~candies:max_rare_candies hits)

let identify g s ~estimate ~max_rare_candies ~slot (r : reading) =
  match r.species with
  | None -> Retry "the caught Pokémon's species did not read"
  | Some species ->
      search_and_refine g s ~estimate ~max_rare_candies ~slot ~species
        r.observation

let after_scent g s model ~advances ~max_rare_candies =
  let estimate =
    advances_estimate model ~advances ~elapsed_ms:(g.elapsed_ms ())
  in
  g.log (Printf.sprintf "Wild advances estimate: %d" estimate);
  match g.catch () with
  | No_battle -> Ok (Retry "catch_wild_for_seed_id(): Failed to trigger battle")
  | Shiny_wild -> Ok Shiny
  | Not_caught why ->
      g.log ("Failed catch: " ^ why);
      Ok (Retry why)
  | Caught { slot; reading } ->
      Ok (identify g s ~estimate ~max_rare_candies ~slot reading)

let from_pond g s model ~advances ~max_rare_candies =
  g.rng_wait ();
  if not (g.sweet_scent ()) then Error "Sweet Scent failed"
  else after_scent g s model ~advances ~max_rare_candies

let run g s model ~advances ~max_rare_candies =
  if not (g.walk_to_pond ()) then Ok (Retry "Failed to detect surf dialog")
  else from_pond g s model ~advances ~max_rare_candies

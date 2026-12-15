(* Port of the egg RNG's seed check (PokemonFRLG_EggRng.cpp), its wild catch
   and Rare Candies (PokemonFRLG_RngLoopRoutines.cpp) and its wild search
   (PokemonFRLG_RngCalibration.cpp). *)

(* Differs: the wait before Sweet Scent cycles the fork's 21 random waits;
   GamePilot's catch (Spore, then balls); a shiny shows by the battle intro
   or the Summary star; the shared Rare Candy loop narrows the hits and spends
   no candy no level would use; the wild history is the caller's. A missed
   Surf question or a Sweet Scent with no battle resets and tries again, where
   the fork fails its battle and stops the program. *)

module MS = Frlg_rng.Rng_miss_search
module T = Frlg_rng.Rng_timings
module CR = Rng_candy_refinement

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
  candy_steps : species:string -> CR.game_steps;
  log : string -> unit;
}

type search =
  species:string ->
  estimate:int ->
  MS.observation ->
  (Rng_miss_searcher.t * MS.hit list) option

type outcome =
  | Seed of { seed : int; hits : Frlg_rng.Rng_calibration_history.state list }
  | Shiny
  | Retry of string
  | No_match

let wild_advances_radius = 4096

(* The fork's four tries: the radius times 1, 2, 4 and 8. *)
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

let state_of (h : MS.hit) =
  { Frlg_rng.Rng_calibration_history.seed = h.seed; advance = h.advance }

let decide g = function
  | [] ->
      g.log "No Wild RNG matches found. Resetting...";
      No_match
  | (h : MS.hit) :: _ as hits ->
      g.log "Wild RNG search finished.";
      Seed { seed = h.seed; hits = List.map state_of hits }

(* The candies stop once the hits agree on a seed: the egg needs the seed
   only. *)
let search_and_refine g (s : search) ~estimate ~max_rare_candies ~slot ~species
    obs =
  match s ~species ~estimate obs with
  | None -> decide g []
  | Some (searcher, hits) ->
      g.log (Printf.sprintf "Number of search hits: %d" (List.length hits));
      let r =
        CR.refine ~log:g.log ~label:"Egg RNG seed ID"
          ~determined:(fun _ hits -> same_seeds hits)
          { max_rare_candies; steps = g.candy_steps ~species; slot }
          searcher obs hits
      in
      decide g r.hits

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

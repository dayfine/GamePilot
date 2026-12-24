(* Port of refine_calibration_with_rare_candy from
   Programs/RngManipulation/PokemonFRLG_RngLoopRoutines.cpp: the candy loop
   (refine), then the decision (calibrate); the candy is use_rare_candy
   (PokemonFRLG_RngNavigation.cpp). The soft reset gives the candies back.
   Differs: stats are read from the Summary. *)

module RMC = Rng_miss_calibration
module S = Rng_miss_searcher

type game_steps = {
  use_rare_candy : slot:int -> bool;
  read_miss : slot:int -> RMC.summary_miss option;
}

let use_candy ~log ~species ~slot =
  let member : Pokemon_battle.Level_up.member =
    { slot; species; nickname = None }
  in
  let result =
    Effects.with_probes Rare_candy_steps.probes (fun () ->
        Rare_candy.run
          (Rare_candy_steps.make ~log)
          Pokemon_battle.Level_up_policy.decline_all ~member)
  in
  log (Rare_candy.describe result);
  match result with
  | Used _ -> true
  | Out_of_candies | Failed _ | Stopped _ -> false

let read_again ~log ~species ~slot =
  match
    Summary_shiny_check.check_summary ~log ~species ~slot ~read_miss:true
  with
  | `Not_shiny miss -> miss
  | `Shiny -> None

let live_game_steps ~log ~species =
  {
    use_rare_candy = (fun ~slot -> use_candy ~log ~species ~slot);
    read_miss = (fun ~slot -> read_again ~log ~species ~slot);
  }

type candies = { max_rare_candies : int; steps : game_steps; slot : int }

let live ~log ~species ~max_rare_candies ~slot =
  if max_rare_candies <= 0 then None
  else Some { max_rare_candies; steps = live_game_steps ~log ~species; slot }

type stop =
  | Determined
  | Out_of_candies
  | Candy_failed
  | Summary_unread
  | No_separating_level

type refined = {
  hits : Frlg_rng.Rng_miss_search.hit list;
  observation : Frlg_rng.Rng_miss_search.observation;
  candies_used : int;
  stop : stop;
}

type loop = {
  log : string -> unit;
  label : string;
  determined :
    Frlg_rng.Rng_miss_search.observation ->
    Frlg_rng.Rng_miss_search.hit list ->
    bool;
  candies : candies;
  search : S.t;
}

let log_refined l ~candies obs hits =
  l.log
    (Printf.sprintf "%s: after Rare Candy %d/%d, observed %s: %d hit(s)."
       l.label candies l.candies.max_rare_candies
       (Frlg_rng.Rng_miss_search.format_observation obs)
       (List.length hits))

(* The candy, then the Summary read again. *)
let candy_reading l =
  let slot = l.candies.slot in
  if not (l.candies.steps.use_rare_candy ~slot) then
    Error (Candy_failed, "Rare Candy failed; deciding on the hits so far.")
  else
    Option.to_result
      ~none:(Summary_unread, "Summary unread after the Rare Candy; deciding.")
      (l.candies.steps.read_miss ~slot)

(* The fork's update_history finishes on hits all one state; its
   result_determined on the caller's rule. *)
let settled l obs hits =
  Frlg_rng.Rng_miss_refine.all_equal hits || l.determined obs hits

(* GamePilot's own: no candy is spent when no level the rest can reach tells
   the states apart. *)
let unsplittable l ~left hits =
  l.log
    (Printf.sprintf
       "%s: no level within %d Rare Candies tells the %d states apart; \
        deciding."
       l.label left (List.length hits))

let rec loop l ~used observation hits =
  let stopped stop = { hits; observation; candies_used = used; stop } in
  let left = l.candies.max_rare_candies - used in
  if settled l observation hits then stopped Determined
  else if left <= 0 then stopped Out_of_candies
  else if
    Option.is_none (S.separating_level l.search ~candies:left observation hits)
  then (
    unsplittable l ~left hits;
    stopped No_separating_level)
  else candy l ~used observation hits

(* One candy, the reading again, the hits that still show it. Differs: narrowed
   (Rng_miss_searcher.refine) where the fork searches afresh with all readings.
   The same while a hit is left: the fork widens its window only while nothing
   in it matches, and the first window held every state showing the first
   reading. Narrowed to none, the fork would widen and may find a farther
   state; we stop with none. A failed candy or unread Summary stops on the hits
   so far (the fork decides twice after a failed candy). *)
and candy l ~used observation hits =
  match candy_reading l with
  | Error (stop, why) ->
      l.log (l.label ^ ": " ^ why);
      { hits; observation; candies_used = used; stop }
  | Ok miss ->
      let used = used + 1 in
      let obs = S.observed l.search ~levels_gained:used miss.observation in
      let hits = S.refine l.search obs hits in
      log_refined l ~candies:used obs hits;
      loop l ~used obs hits

(* One loop for every miss: the fork passes each caller's result_determined
   (the egg's pond seed check its same_seeds). It decides after every search
   (update_history), but Rng_miss_calibration.decide records nothing until it
   decides, so calibrate deciding once on the last hits is the same. *)
let refine ~log ~label ?determined candies search observation hits =
  let determined = Option.value determined ~default:(S.determined search) in
  loop { log; label; determined; candies; search } ~used:0 observation hits

let no_candies =
  {
    max_rare_candies = 0;
    steps =
      {
        use_rare_candy = (fun ~slot:_ -> false);
        read_miss = (fun ~slot:_ -> None);
      };
    slot = 0;
  }

let calibrate ~log ~label ~species ~encounter ~target ?persistence
    ?(candies = no_candies) ?(on_hits = fun _ _ _ -> ()) correction obs =
  let advances_radius = Frlg_rng.Rolling_calibrator.advances_radius in
  match
    RMC.search_miss ~log ~label ~species ~encounter ~target ~advances_radius obs
  with
  | None -> (correction.RMC.calibrator, None)
  | Some (search, obs, hits) -> (
      let r = refine ~log ~label candies search obs hits in
      on_hits search r.observation r.hits;
      match
        RMC.decide ~log ~label ?persistence ~force_finish:true correction r.hits
      with
      | Decided d -> d
      | Undetermined -> (correction.calibrator, None))

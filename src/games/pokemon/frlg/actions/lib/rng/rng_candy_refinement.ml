(* Port of refine_calibration_with_rare_candy from
   Programs/RngManipulation/PokemonFRLG_RngLoopRoutines.cpp. *)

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

type loop = {
  log : string -> unit;
  label : string;
  persistence : RMC.persistence option;
  candies : candies;
  correction : RMC.correction;
  search : S.t;
}

let decide l ~force_finish hits =
  RMC.decide ~log:l.log ~label:l.label ?persistence:l.persistence ~force_finish
    l.correction hits

let forced l hits =
  match decide l ~force_finish:true hits with
  | Decided r -> r
  | Undetermined -> (l.correction.calibrator, None)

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
    Error "Rare Candy failed; deciding on the hits so far."
  else
    Option.to_result ~none:"Summary unread after the Rare Candy; deciding."
      (l.candies.steps.read_miss ~slot)

(* One candy, the reading again, the hits that still show it. *)
let rec refine l ~used hits =
  match candy_reading l with
  | Error why ->
      l.log (l.label ^ ": " ^ why);
      forced l hits
  | Ok miss ->
      let used = used + 1 in
      let obs = S.observed l.search ~levels_gained:used miss.observation in
      let hits = S.refine l.search obs hits in
      log_refined l ~candies:used obs hits;
      let force_finish =
        used >= l.candies.max_rare_candies || S.determined l.search obs hits
      in
      next l ~used obs hits (decide l ~force_finish hits)

(* GamePilot's own: no candy is spent when no level the rest can reach tells
   the states apart. *)
and next l ~used obs hits = function
  | RMC.Decided r -> r
  | Undetermined ->
      let left = l.candies.max_rare_candies - used in
      if Option.is_some (S.separating_level l.search ~candies:left obs hits)
      then refine l ~used hits
      else unsplittable l ~left hits

and unsplittable l ~left hits =
  l.log
    (Printf.sprintf
       "%s: no level within %d Rare Candies tells the %d states apart; \
        deciding."
       l.label left (List.length hits));
  forced l hits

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
    ?(candies = no_candies) correction obs =
  let advances_radius = Frlg_rng.Rolling_calibrator.advances_radius in
  match
    RMC.search_miss ~log ~label ~species ~encounter ~target ~advances_radius obs
  with
  | None -> (correction.RMC.calibrator, None)
  | Some (search, obs, hits) ->
      let l = { log; label; persistence; candies; correction; search } in
      let force_finish =
        candies.max_rare_candies <= 0 || S.determined search obs hits
      in
      next l ~used:0 obs hits (decide l ~force_finish hits)

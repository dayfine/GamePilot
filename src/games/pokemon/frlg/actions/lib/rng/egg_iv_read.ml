(* GamePilot's own: a hatched egg's IVs pinned by Rare Candies and Summary
   readings. *)

module MS = Frlg_rng.Rng_miss_search
module R = Frlg_rng.Stat_iv_ranges
module CR = Rng_candy_refinement

type read = {
  log : string -> unit;
  candies : CR.candies;
  base : Frlg_rng.Base_stats.stats;
}

let meet first next =
  match (first, next) with
  | Some (a : R.range), Some (b : R.range) ->
      let low = max a.low b.low and high = min a.high b.high in
      if low <= high then Some { R.low; high } else first
  | None, _ -> next
  | _, None -> first

let intersect (a : R.t) (b : R.t) : R.t =
  {
    hp = meet a.hp b.hp;
    attack = meet a.attack b.attack;
    defense = meet a.defense b.defense;
    spatk = meet a.spatk b.spatk;
    spdef = meet a.spdef b.spdef;
    speed = meet a.speed b.speed;
  }

let one = function Some (r : R.range) -> r.low = r.high | None -> false

let pinned (t : R.t) =
  List.for_all one [ t.hp; t.attack; t.defense; t.spatk; t.spdef; t.speed ]

let ranges base (obs : MS.observation) =
  match (obs.nature, obs.stats) with
  | Some nature, Some stats ->
      Some (R.of_stats ~base ~nature ~level:obs.level stats)
  | _ -> None

let log_reading g (obs : MS.observation) here together =
  g.log
    (Printf.sprintf "IV read: Lv%d %s; this reading: %s; together: %s" obs.level
       (MS.format_observation obs)
       (R.format here) (R.format together))

let stop g why together =
  g.log (Printf.sprintf "IV read: %s; IVs %s" why (R.format together));
  Some together

(* One candy and its reading: the IVs together after it, or why not. *)
let candy g together =
  let slot = g.candies.slot in
  if not (g.candies.steps.use_rare_candy ~slot) then Error "Rare Candy failed"
  else
    match
      Option.bind (g.candies.steps.read_miss ~slot)
        (fun (m : Rng_miss_calibration.summary_miss) ->
          Option.map (fun r -> (m.observation, r)) (ranges g.base m.observation))
    with
    | None -> Error "Summary unread after the Rare Candy"
    | Some (obs, here) ->
        let together = intersect together here in
        log_reading g obs here together;
        Ok together

let rec loop g ~used together =
  if pinned together then stop g "pinned" together
  else if used >= g.candies.max_rare_candies then
    stop g (Printf.sprintf "%d Rare Candies used, not pinned" used) together
  else
    match candy g together with
    | Error why -> stop g why together
    | Ok together -> loop g ~used:(used + 1) together

let run ~log candies ~base obs =
  let g = { log; candies; base } in
  match ranges base obs with
  | None ->
      g.log "IV read: the hatched reading has no nature or stats.";
      None
  | Some here ->
      log_reading g obs here here;
      loop g ~used:0 here

(* GamePilot's own: a hatched egg's IVs pinned by Rare Candies and Summary
   readings. *)

module MS = Frlg_rng.Rng_miss_search
module R = Frlg_rng.Stat_iv_ranges
module Refine = Egg_calibration_refine

type t = { base : Frlg_rng.Base_stats.stats; max_candies : int }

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

let ranges t (obs : MS.observation) =
  match (obs.nature, obs.stats) with
  | Some nature, Some stats ->
      Some (R.of_stats ~base:t.base ~nature ~level:obs.level stats)
  | _ -> None

let log_reading (g : Refine.game_steps) (obs : MS.observation) here together =
  g.log
    (Printf.sprintf "IV read: Lv%d %s; this reading: %s; together: %s" obs.level
       (MS.format_observation obs)
       (R.format here) (R.format together))

let stop (g : Refine.game_steps) why together =
  g.log (Printf.sprintf "IV read: %s; IVs %s" why (R.format together));
  Some together

(* One candy and its reading: the IVs together after it, or why not. *)
let candy (g : Refine.game_steps) t together =
  if not (g.use_rare_candy ()) then Error "Rare Candy failed"
  else
    match
      Option.bind (g.read_again ()) (fun o ->
          Option.map (fun r -> (o, r)) (ranges t o))
    with
    | None -> Error "Summary unread after the Rare Candy"
    | Some (obs, here) ->
        let together = intersect together here in
        log_reading g obs here together;
        Ok together

let rec loop g t ~used together =
  if pinned together then stop g "pinned" together
  else if used >= t.max_candies then
    stop g (Printf.sprintf "%d Rare Candies used, not pinned" used) together
  else
    match candy g t together with
    | Error why -> stop g why together
    | Ok together -> loop g t ~used:(used + 1) together

let run (g : Refine.game_steps) t obs =
  match ranges t obs with
  | None ->
      g.log "IV read: the hatched reading has no nature or stats.";
      None
  | Some here ->
      log_reading g obs here here;
      loop g t ~used:0 here

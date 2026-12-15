(* GamePilot's own egg miss search over Egg_search's held and pickup draws.
   The held step's roll and the PID's low half come from the held advance; the
   high half, the IVs and the inherited stats from the pickup advance
   (pokefirered daycare.c: _TriggerPendingDaycareEgg, SetInitialEggData,
   InheritIVs). *)

module G = Pokemon_generation
module E = Egg_search
module MS = Rng_miss_search
module R = Stat_iv_ranges

type window = {
  seeds : int list;
  target_seed : int;
  target_advance : int;
  radius : int;
}

type hit = {
  held : Rng_state.t;
  pickup : Rng_state.t;
  egg : E.egg;
  held_delta : int;
  pickup_delta : int;
  shiny : G.shiny_type;
}

let pickup_methods : Rng_state.rng_method list =
  [ Method1; Method2; Method3; Method4 ]

let advances w =
  let low = max 0 (w.target_advance - w.radius) in
  List.init (w.target_advance + w.radius - low + 1) (( + ) low)

let states w rng_method =
  List.concat_map
    (fun seed ->
      List.map
        (fun advance -> Rng_state.of_seed ~seed ~advance rng_method)
        (advances w))
    w.seeds

(* A stat's IV as hatched: its parent's when inherited and the parents are
   known, the egg's own when not inherited; [None] when inherited from an
   unknown parent. *)
let hatched_iv parents inherited own get =
  match (inherited, parents) with
  | None, _ -> Some (get own)
  | Some _, None -> None
  | Some E.Parent_a, Some (p : E.parents) -> Some (get p.parent_a)
  | Some E.Parent_b, Some p -> Some (get p.parent_b)

let stat_ok parents range inherited own get =
  match hatched_iv parents inherited own get with
  | None -> true
  | Some iv -> R.allows range iv

let ivs_ok ~(base_stats : Base_stats.entry) ?parents (obs : MS.observation)
    (egg : E.egg) =
  match obs.stats with
  | None -> true
  | Some read ->
      let r =
        R.of_stats ~base:base_stats.base ~nature:egg.nature ~level:obs.level
          read
      in
      let i = egg.inheritance and own = egg.ivs in
      let ok = stat_ok parents in
      ok r.hp i.hp own (fun (v : G.ivs) -> v.hp)
      && ok r.attack i.attack own (fun v -> v.attack)
      && ok r.defense i.defense own (fun v -> v.defense)
      && ok r.spatk i.spatk own (fun v -> v.spatk)
      && ok r.spdef i.spdef own (fun v -> v.spdef)
      && ok r.speed i.speed own (fun v -> v.speed)

let shows ~(base_stats : Base_stats.entry) ?parents (obs : MS.observation)
    (egg : E.egg) =
  (match obs.nature with None -> true | Some n -> egg.nature = n)
  && MS.gender_matches ~obs:obs.gender
       (Base_stats.gender_of_pid ~pid:egg.pid
          ~gender_threshold:base_stats.gender_threshold)
  && ivs_ok ~base_stats ?parents obs egg

(* The held state's low half alone fixes the gender: skip a held state whose
   gender cannot show. *)
let held_gender_ok ~(base_stats : Base_stats.entry) (obs : MS.observation) held
    =
  MS.gender_matches ~obs:obs.gender
    (Base_stats.gender_of_pid ~pid:(E.held_pid_low held)
       ~gender_threshold:base_stats.gender_threshold)

let rank w (st : Rng_state.t) =
  ( (if st.seed = w.target_seed then 0 else 1),
    abs (st.advance - w.target_advance) )

let order ~held ~pickup a b =
  let sa, da = rank held a.held and sb, db = rank held b.held in
  let pa, ea = rank pickup a.pickup and pb, eb = rank pickup b.pickup in
  compare (sa + pa, da + ea) (sb + pb, db + eb)

let hit ~held ~pickup ~tid_xor_sid (h : Rng_state.t) (p : Rng_state.t) egg =
  {
    held = h;
    pickup = p;
    egg;
    held_delta = h.advance - held.target_advance;
    pickup_delta = p.advance - pickup.target_advance;
    shiny = G.shiny_type_of_pid egg.E.pid ~tid_xor_sid;
  }

(* The pickup states whose egg, with [h]'s low half, shows the reading. *)
let held_hits ~shows ~make pickups (h : Rng_state.t) =
  let held_pid_low = E.held_pid_low h in
  List.filter_map
    (fun p ->
      let egg = E.egg_of_pickup p ~held_pid_low in
      if shows egg then Some (make h p egg) else None)
    pickups

let search ~base_stats ~compatibility ?parents ~tid ~sid ~held ~pickup obs =
  let pickups = List.concat_map (states pickup) pickup_methods in
  let making_held st =
    E.egg_held compatibility st && held_gender_ok ~base_stats obs st
  in
  let shows = shows ~base_stats ?parents obs in
  let make = hit ~held ~pickup ~tid_xor_sid:(tid lxor sid) in
  List.filter making_held (states held Any)
  |> List.concat_map (held_hits ~shows ~make pickups)
  |> List.stable_sort (order ~held ~pickup)

let method_name : Rng_state.rng_method -> string = function
  | Method1 -> "M1"
  | Method2 -> "M2"
  | Method3 -> "M3"
  | Method4 -> "M4"
  | Any -> "any"

let shiny_name : G.shiny_type -> string = function
  | Normal -> "not shiny"
  | Star -> "star shiny"
  | Square -> "square shiny"

let inherited (egg : E.egg) =
  let i = egg.inheritance in
  let name = function E.Parent_a -> "A" | E.Parent_b -> "B" in
  List.filter_map
    (fun (stat, p) -> Option.map (fun p -> stat ^ "<" ^ name p) p)
    [
      ("HP", i.hp);
      ("Atk", i.attack);
      ("Def", i.defense);
      ("SpA", i.spatk);
      ("SpD", i.spdef);
      ("Spe", i.speed);
    ]
  |> String.concat " "

let signed n = if n >= 0 then Printf.sprintf "+%d" n else string_of_int n

let format_hit h =
  let v = h.egg.ivs in
  Printf.sprintf
    "held %04X@%d (%s), pickup %04X@%d (%s) %s: PID %08X %s, %s; own IVs \
     %d/%d/%d/%d/%d/%d, inherits %s"
    h.held.seed h.held.advance (signed h.held_delta) h.pickup.seed
    h.pickup.advance (signed h.pickup_delta)
    (method_name h.pickup.rng_method)
    h.egg.pid
    (Option.value ~default:"?" (Base_stats.nature_name h.egg.nature))
    (shiny_name h.shiny) v.hp v.attack v.defense v.spatk v.spdef v.speed
    (inherited h.egg)

let report = function
  | [] -> "Egg miss: no held and pickup pair near the targets shows the egg."
  | best :: _ as hits ->
      Printf.sprintf "Egg miss: %d pair(s) match; nearest %s" (List.length hits)
        (format_hit best)

module BS = Frlg_rng.Base_stats
module G = Frlg_rng.Pokemon_generation
module D = Frlg_battle.Move_damage
module T = Frlg_battle.Type_chart
module CS = Pokemon_catch.Catch_state
module CP = Pokemon_catch.Chip_plan

type chipper = {
  slot : int;
  species : string;
  level : int;
  moves : string list;
  attack : int option;
  sp_attack : int option;
  ko_risk : float;
  ko_budget : float;
}

type foe = { species : string; level : int; nature : int; ivs : G.ivs }

type tables = {
  base_stats : BS.t;
  species : Frlg_battle.Species_battle.t;
  moves : Frlg_battle.Move_powers.t;
}

let ( let* ) = Result.bind
let hp_bar_segments = 12
let default_ko_risk = 0.05
let default_ko_budget = 0.03

let chip_effects =
  [
    "hit";
    "high-critical";
    "flinch-hit";
    "paralyze-hit";
    "freeze-hit";
    "speed-down-hit";
    "attack-down-hit";
    "defense-down-hit";
    "special-attack-down-hit";
    "special-defense-down-hit";
    "accuracy-down-hit";
    "always-hit";
    "absorb";
    "quick-attack";
    "pursuit";
    "gust";
  ]

(* pret's CALC_STAT: (2 base + IV + EV / 4) * level / 100 + 5, then nature
   x11/10 or x9/10. *)
let max_iv = 31
let max_ev_points = 63
let percent = 100
let stat_bonus = 5
let nature_up = 110
let nature_down = 90

let raw_stat ~base ~iv ~ev_points ~level =
  (((2 * base) + iv + ev_points) * level / percent) + stat_bonus

(* The chipper's stat: weakest (no badge) and strongest (badge boost). *)
let stat_range ~base ~level = function
  | Some stat -> (stat, D.badge_boost stat)
  | None ->
      let low = raw_stat ~base ~iv:0 ~ev_points:0 ~level * nature_down / percent
      and high =
        raw_stat ~base ~iv:max_iv ~ev_points:max_ev_points ~level
        * nature_up / percent
      in
      (low, D.badge_boost high)

let find what f x =
  Option.to_result ~none:(Printf.sprintf "no %s data for %s" what x) (f x)

type side = { stats : BS.stats; types : string list }

let foe_side t (foe : foe) =
  let* entry = find "base stat" (BS.find t.base_stats) foe.species in
  let* data =
    find "species" (Frlg_battle.Species_battle.find t.species) foe.species
  in
  let stats =
    BS.compute_stats ~base:entry.base ~nature:foe.nature ~ivs:foe.ivs
      ~level:foe.level
  in
  Ok { stats; types = data.types }

(* The stat a move uses: its base, the plan's value, the foe's defense. *)
let stats_used (c : chipper) (foe : side) ~(base : BS.stats) ~physical =
  if physical then (base.atk, c.attack, foe.stats.def)
  else (base.spa, c.sp_attack, foe.stats.spd)

(* Every roll, without and with a critical hit, at the strongest stats. *)
let hits ~of_hp h (m : Frlg_battle.Move_powers.move) : CP.hit_share list =
  let crit = D.crit_chance ~high_critical:(m.effect_name = "high-critical") in
  let rolls = D.highest_roll - D.lowest_roll + 1 in
  let each ~crit:c chance roll : CP.hit_share =
    {
      share = of_hp (D.damage h ~crit:c ~roll:(D.lowest_roll + roll));
      chance = chance /. float_of_int rolls;
    }
  in
  List.init rolls (each ~crit:false (1.0 -. crit))
  @ List.init rolls (each ~crit:true crit)

let share (c : chipper) (foe : side) ~base ~types move_slot
    (m : Frlg_battle.Move_powers.move) move_type : CP.move =
  let physical = T.is_physical move_type in
  let stat_base, given, defense = stats_used c foe ~base ~physical in
  let low, high = stat_range ~base:stat_base ~level:c.level given in
  let hit attack : D.hit =
    {
      level = c.level;
      attack;
      defense;
      power = m.power;
      physical;
      stab = List.mem move_type types;
      matchups = T.matchups ~move_type ~defender:foe.types;
    }
  in
  let of_hp n = float_of_int n /. float_of_int foe.stats.hp in
  {
    slot = c.slot;
    move_slot;
    least = of_hp (fst (D.range (hit low)));
    most = of_hp (snd (D.range (hit high)));
    hits = hits ~of_hp (hit high) m;
  }

(* Damage the game sets whatever the stats (pret's data/battle_scripts_1.s:
   [dmgtolevel] for Night Shade and Seismic Toss, [setword gBattleMoveDamage]
   20 for Sonic Boom and 40 for Dragon Rage): no roll, no critical hit, and
   [typecalc] still leaves an immune type (Ghost to Seismic Toss and Sonic
   Boom, Normal to Night Shade) untouched. *)
let sonic_boom_damage = 20
let dragon_rage_damage = 40

let fixed_damage ~level = function
  | "level-damage" -> Some level
  | "sonicboom" -> Some sonic_boom_damage
  | "dragon-rage" -> Some dragon_rage_damage
  | _ -> None

let immune ~move_type (foe : side) =
  List.mem T.Immune (T.matchups ~move_type ~defender:foe.types)

(* Its one damage: it knocks the foe out only from that HP or less. *)
let fixed_share (c : chipper) (foe : side) move_slot damage : CP.move =
  let share = float_of_int damage /. float_of_int foe.stats.hp in
  {
    slot = c.slot;
    move_slot;
    least = share;
    most = share;
    hits = [ { share; chance = 1.0 } ];
  }

let chip_move t (c : chipper) foe ~base ~types move_slot slug =
  let* m = find "move" (Frlg_battle.Move_powers.find t.moves) slug in
  match (m.move_type, fixed_damage ~level:c.level m.effect_name) with
  | Some move_type, Some damage ->
      if immune ~move_type foe then Ok None
      else Ok (Some (fixed_share c foe move_slot damage))
  | Some move_type, None when m.power > 1 && List.mem m.effect_name chip_effects
    ->
      Ok (Some (share c foe ~base ~types move_slot m move_type))
  | Some _, None | None, _ -> Ok None

let chip_moves t (c : chipper) (foe : foe) =
  let* entry = find "base stat" (BS.find t.base_stats) c.species in
  let* data =
    find "species" (Frlg_battle.Species_battle.find t.species) c.species
  in
  let* side = foe_side t foe in
  let add acc (i, slug) =
    let* moves = acc in
    let* m =
      chip_move t c side ~base:entry.base ~types:data.types (i + 1) slug
    in
    Ok (Option.fold ~none:moves ~some:(fun m -> moves @ [ m ]) m)
  in
  let* moves =
    List.fold_left add (Ok []) (List.mapi (fun i s -> (i, s)) c.moves)
  in
  Ok (moves, side)

(* The best-odds ratio less one segment, in whole segments: a read at or
   below it means a true HP at or below the best-odds HP. *)
let read_target best =
  let segments = float_of_int hp_bar_segments in
  let k = truncate (best *. segments) - 1 in
  float_of_int (Int.max 1 k) /. segments

let plan t ~ball (c : chipper) (foe : foe) =
  let* ball_mult = find "ball" Frlg_battle.Catch_odds.ball_multiplier ball in
  let* data =
    find "species" (Frlg_battle.Species_battle.find t.species) foe.species
  in
  let* moves, side = chip_moves t c foe in
  let best =
    Frlg_battle.Catch_odds.best_hp_ratio ~catch_rate:data.catch_rate
      ~ball:ball_mult ~max_hp:side.stats.hp
  in
  let hp_error = 1.0 /. float_of_int hp_bar_segments in
  Ok
    ( ({
         moves;
         hp_error;
         ko_risk = c.ko_risk;
         ko_budget = c.ko_budget;
         require_status = true;
       }
        : CP.t),
      read_target best )

let load_tables () =
  let read path = Repo_io.Repo_files.read_bytes path in
  let* base_stats = BS.load () in
  let* species =
    Result.bind
      (read Frlg_battle.Species_battle.path)
      Frlg_battle.Species_battle.of_string
  in
  let* moves =
    Result.bind
      (read Trainer_attackers.move_powers_file)
      Frlg_battle.Move_powers.of_string
  in
  Ok { base_stats; species; moves }

(* Its knock-out chance from a full HP read: the least HP is a segment less. *)
let describe_move hp_error (m : CP.move) =
  let ko = CP.ko_chance m (1.0 -. hp_error) in
  Printf.sprintf "move %d: %.0f-%.0f%% (KO %.1f%% from full)" m.move_slot
    (m.least *. 100.0) (m.most *. 100.0) (ko *. 100.0)

let with_plan (c : chipper) (policy : CS.policy) (chip, target) =
  let wall : CS.wall_config =
    { slot = c.slot; heal_move_slot = None; hp_floor = 0.0 }
  in
  {
    policy with
    chip_plan = Some chip;
    false_swiper = None;
    foe_hp_target = target;
    foe_hp_rechip = target;
    wall = Some (Option.value policy.wall ~default:wall);
  }

let describe_plan (c : chipper) ((chip : CP.t), target) =
  Printf.sprintf
    "FRLG catch: chip plan to %.0f%% read, risky chips to %.1f%% KO a hit, \
     %.1f%% a battle, slot %d: %s"
    (target *. 100.0) (chip.ko_risk *. 100.0) (chip.ko_budget *. 100.0) c.slot
    (String.concat ", " (List.map (describe_move chip.hp_error) chip.moves))

let apply ~log ~ball (c : chipper) foe (policy : CS.policy) =
  match Result.bind (load_tables ()) (fun t -> plan t ~ball c foe) with
  | Error e ->
      log ("FRLG catch: no chip plan (" ^ e ^ "): chipping as planned");
      policy
  | Ok planned ->
      log (describe_plan c planned);
      with_plan c policy planned

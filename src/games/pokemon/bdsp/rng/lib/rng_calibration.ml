type adjustment = Neutral | Raised | Lowered

(* Natures come in rows of five: [nature / 5] is the raised stat and
   [nature mod 5] the lowered one, in [nature_stats] order. *)
type nature_table = { count : int; stats : int }

let nature_table = { count = 25; stats = 5 }

(* Hardy, Docile, Serious, Bashful and Quirky raise and lower the same stat. *)
let row_adjustment ~raised ~lowered stat_index =
  if raised = lowered then Neutral
  else if stat_index = raised then Raised
  else if stat_index = lowered then Lowered
  else Neutral

let nature_adjustment ~nature ~stat_index =
  if
    nature < 0
    || nature >= nature_table.count
    || stat_index >= nature_table.stats
  then Neutral
  else
    row_adjustment
      ~raised:(nature / nature_table.stats)
      ~lowered:(nature mod nature_table.stats)
      stat_index

type 'a per_stat = 'a Static_encounter.per_stat = {
  hp : 'a;
  attack : 'a;
  defense : 'a;
  spatk : 'a;
  spdef : 'a;
  speed : 'a;
}

(* The C++ formulas run in [uint16_t]; each step wraps as it does there. *)
type word16 = { mask : int; sign_bit : int }

let word16 = { mask = 0xFFFF; sign_bit = 0x8000 }
let uint16 value = value land word16.mask

let int16 value =
  if value >= word16.sign_bit then value - (word16.mask + 1) else value

type stat_formula = {
  percent : int;
  ev_divisor : int;
  hp_bonus : int;
  other_bonus : int;
  raised_percent : int;
  lowered_percent : int;
}

let stat_formula =
  {
    percent = 100;
    ev_divisor = 4;
    hp_bonus = 10;
    other_bonus = 5;
    raised_percent = 110;
    lowered_percent = 90;
  }

let base_term ~base ~level ~iv =
  let ev = 0 in
  let stat = uint16 ((2 * base) + iv + (ev / stat_formula.ev_divisor)) in
  uint16 (stat * level) / stat_formula.percent

let calc_stats_hp ~base ~level ~iv =
  uint16 (base_term ~base ~level ~iv + level + stat_formula.hp_bonus)

let calc_stats_nonhp ~base ~level ~iv adjustment =
  let stat = uint16 (base_term ~base ~level ~iv + stat_formula.other_bonus) in
  match adjustment with
  | Neutral -> stat
  | Raised -> uint16 (stat * stat_formula.raised_percent) / stat_formula.percent
  | Lowered ->
      uint16 (stat * stat_formula.lowered_percent) / stat_formula.percent

(* Indices into the nature table for each stat. *)
type nature_indices = {
  attack : int;
  defense : int;
  speed : int;
  spatk : int;
  spdef : int;
}

let nature_index = { attack = 0; defense = 1; speed = 2; spatk = 3; spdef = 4 }

let expected_stats (generated : Static_encounter.pokemon) ~base_stats ~level =
  let ivs = generated.ivs in
  let other base iv stat_index =
    int16
      (calc_stats_nonhp ~base ~level ~iv
         (nature_adjustment ~nature:generated.nature ~stat_index))
  in
  {
    hp = int16 (calc_stats_hp ~base:base_stats.hp ~level ~iv:ivs.hp);
    attack = other base_stats.attack ivs.attack nature_index.attack;
    defense = other base_stats.defense ivs.defense nature_index.defense;
    spatk = other base_stats.spatk ivs.spatk nature_index.spatk;
    spdef = other base_stats.spdef ivs.spdef nature_index.spdef;
    speed = other base_stats.speed ivs.speed nature_index.speed;
  }

type starter = Turtwig | Chimchar | Piplup

let starter_base_stats = function
  | Turtwig ->
      { hp = 55; attack = 68; defense = 64; spatk = 45; spdef = 55; speed = 31 }
  | Chimchar ->
      { hp = 44; attack = 58; defense = 44; spatk = 58; spdef = 44; speed = 61 }
  | Piplup ->
      { hp = 53; attack = 51; defense = 53; spatk = 61; spdef = 56; speed = 40 }

type observed = {
  nature : int option;
  gender : Static_encounter.gender option;
  shiny : bool option;
  stats : int option per_stat;
  base_stats : int per_stat;
  level : int;
}

(* A reading that was not taken rules nothing out. *)
let fits observed expected =
  match observed with None -> true | Some value -> value = expected

let stats_fit (observed : int option per_stat) (expected : int per_stat) =
  fits observed.hp expected.hp
  && fits observed.attack expected.attack
  && fits observed.defense expected.defense
  && fits observed.spatk expected.spatk
  && fits observed.spdef expected.spdef
  && fits observed.speed expected.speed

let consistent_with (generated : Static_encounter.pokemon) observed =
  fits observed.nature generated.nature
  && fits observed.gender generated.gender
  && fits observed.shiny (generated.shiny <> Static_encounter.Not_shiny)
  && stats_fit observed.stats
       (expected_stats generated ~base_stats:observed.base_stats
          ~level:observed.level)

type hit = { advance : int; offset : int }
type miss = { candidates : int; reason : string }

let no_candidate_reason ~radius ~intended_advance =
  Printf.sprintf
    "no advance within %d of %d produces that Pokemon. Either the recovered \
     state was wrong, or the press missed by more than the search covered."
    radius intended_advance

let several_candidates_reason (matches : Static_encounter.hit list) =
  Printf.sprintf
    "%d advances fit what was read (%s), so which one was hit cannot be told \
     apart here."
    (List.length matches)
    (String.concat ", "
       (List.map
          (fun (m : Static_encounter.hit) -> string_of_int m.advances)
          matches))

let identify_hit_advance ?(synchronize_nature = None) state template
    ~intended_advance ~radius observed =
  let first =
    if intended_advance > radius then intended_advance - radius else 0
  in
  let searcher =
    Static_encounter.searcher state template ~tsv:0 ~synchronize_nature
  in
  let matches =
    Static_encounter.scan searcher ~min_advances:first
      ~max_advances:(intended_advance + radius) ~accept:(fun candidate ->
        consistent_with candidate observed)
  in
  match matches with
  | [] ->
      Error
        {
          candidates = 0;
          reason = no_candidate_reason ~radius ~intended_advance;
        }
  | [ only ] ->
      Ok { advance = only.advances; offset = only.advances - intended_advance }
  | several ->
      Error
        {
          candidates = List.length several;
          reason = several_candidates_reason several;
        }

let advances_between ~from ~to_ ~search_max =
  let rng = Xorshift128.create from in
  let rec walk steps =
    if steps > search_max then None
    else if Xorshift128.state rng = to_ then Some steps
    else (
      ignore (Xorshift128.next rng);
      walk (steps + 1))
  in
  walk 0

module B = Frlg_rng.Base_stats

type range = Frlg_rng.Stat_iv_ranges.range
type feed = { protein : int; iron : int }
type plan = Feed of feed | Never_equal | Ivs_unsure

let none = { protein = 0; iron = 0 }
let max_of_one = 10
let evs_per_vitamin = 10

(* The stat formula adds a quarter of a stat's EVs to its IV. *)
let evs_per_iv = 4
let with_evs iv vitamins = iv + (vitamins * evs_per_vitamin / evs_per_iv)

(* The Attack and Defense of one IV pair after the feed. *)
let attack_defense ~base ~nature ~level feed (attack_iv, defense_iv) =
  let ivs : Frlg_rng.Pokemon_generation.ivs =
    {
      hp = 0;
      attack = with_evs attack_iv feed.protein;
      defense = with_evs defense_iv feed.iron;
      spatk = 0;
      spdef = 0;
      speed = 0;
    }
  in
  let stats = B.compute_stats ~base ~nature ~ivs ~level in
  (stats.atk, stats.def)

let ivs_of (r : range) = List.init (r.high - r.low + 1) (( + ) r.low)

let iv_pairs ~attack ~defense =
  List.concat_map
    (fun a -> List.map (fun d -> (a, d)) (ivs_of defense))
    (ivs_of attack)

(* Every feed, the fewest vitamins first. *)
let feeds =
  let counts = List.init (max_of_one + 1) Fun.id in
  List.concat_map
    (fun protein -> List.map (fun iron -> { protein; iron }) counts)
    counts
  |> List.stable_sort (fun a b ->
         compare (a.protein + a.iron) (b.protein + b.iron))

let plan ~base ~nature ~level ~attack ~defense =
  let pairs = iv_pairs ~attack ~defense in
  let equal feed pair =
    let attack, defense = attack_defense ~base ~nature ~level feed pair in
    attack = defense
  in
  match List.find_opt (fun f -> List.for_all (equal f) pairs) feeds with
  | Some feed -> Feed feed
  | None when List.exists (fun f -> List.exists (equal f) pairs) feeds ->
      Ivs_unsure
  | None -> Never_equal

let fits ~base ~nature ~level ~attack ~defense feed (read : B.stats) =
  List.exists
    (fun pair ->
      attack_defense ~base ~nature ~level feed pair = (read.atk, read.def))
    (iv_pairs ~attack ~defense)

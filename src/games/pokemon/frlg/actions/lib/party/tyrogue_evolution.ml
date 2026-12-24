module F = Pokemon_engine.Failure
module R = Frlg_rng.Stat_iv_ranges
module V = Equal_stats_vitamins

type reading = {
  species : string option;
  shiny : bool;
  observation : Frlg_rng.Rng_miss_search.observation;
}

type game_steps = {
  read_summary : slot:int -> (reading option, F.cause) result;
  count_item : string -> (int option, F.cause) result;
  use_candy : slot:int -> evolve:bool -> (unit, F.cause) result;
  use_vitamin : slot:int -> string -> (unit, F.cause) result;
  log : string -> unit;
}

let tyrogue = "tyrogue"
let hitmontop = "hitmontop"
let evolution_level = 20
let last_level = evolution_level - 1
let ( let* ) = Result.bind

let fail ?repeats code fmt =
  Printf.ksprintf (fun d -> Error (F.cause ?repeats code d)) fmt

(* What the readings so far say of the Tyrogue. *)
type known = { level : int; nature : int; attack : R.range; defense : R.range }
type run = { steps : game_steps; base : Frlg_rng.Base_stats.stats; slot : int }

let read_species run want =
  let* read = run.steps.read_summary ~slot:run.slot in
  match read with
  | None -> fail "stats_unread" "slot %d's summary did not read" run.slot
  | Some r when r.species <> Some want ->
      fail "species_wrong" "slot %d is %s, not %s" run.slot
        (Option.value r.species ~default:"unread")
        want
  | Some r when not r.shiny ->
      fail "not_shiny" "slot %d's %s shows no shiny star" run.slot want
  | Some r -> Ok r.observation

let read_tyrogue run =
  let* o = read_species run tyrogue in
  match (o.nature, o.stats) with
  | Some nature, Some stats -> Ok (o.level, nature, stats)
  | _ ->
      fail "stats_unread" "the Lv %d summary's nature or stats did not read"
        o.level

(* The IVs one reading allows; the Tyrogue has had no EVs yet. *)
let known_of run =
  let* level, nature, stats = read_tyrogue run in
  let ivs = R.of_stats ~base:run.base ~nature ~level stats in
  match (ivs.attack, ivs.defense) with
  | Some attack, Some defense ->
      run.steps.log
        (Printf.sprintf "Tyrogue: Lv %d, Atk %d, Def %d; IVs %s." level
           stats.atk stats.def (R.format ivs));
      Ok { level; nature; attack; defense }
  | _ ->
      fail "stats_inconsistent"
        "no IV gives Atk %d and Def %d at Lv %d: a misread, or it has EVs from \
         battles or vitamins"
        stats.atk stats.def level

let meet (a : R.range) (b : R.range) =
  let low = max a.low b.low and high = min a.high b.high in
  if low <= high then Some { R.low; high } else None

(* The reading a candy later, added to those before it. *)
let narrowed before next =
  if next.level <> before.level + 1 then
    fail "level_wrong" "the summary reads Lv %d after a candy at Lv %d"
      next.level before.level
  else if next.nature <> before.nature then
    fail "stats_inconsistent" "the nature reads another at Lv %d" next.level
  else
    match
      (meet before.attack next.attack, meet before.defense next.defense)
    with
    | Some attack, Some defense -> Ok { next with attack; defense }
    | _ ->
        fail "stats_inconsistent"
          "the stats at Lv %d allow no IV the levels before did" next.level

let rec to_last_level run known =
  if known.level >= last_level then Ok known
  else
    let* () = run.steps.use_candy ~slot:run.slot ~evolve:false in
    let* next = known_of run in
    let* known = narrowed known next in
    to_last_level run known

let counted run item =
  let* count = run.steps.count_item item in
  match count with
  | Some n -> Ok n
  | None -> fail "bag_unread" "the %s count did not read" item

(* The candies to Lv 20, the evolving one too, before the first is used. *)
let enough_candies run known =
  let needed = evolution_level - known.level in
  let* held = counted run "rare-candy" in
  if held >= needed then Ok ()
  else
    fail ~repeats:true "out_of_candies"
      "%d Rare Candies in the bag, %d needed from Lv %d to %d" held needed
      known.level evolution_level

let range_text (r : R.range) = Printf.sprintf "%d-%d" r.low r.high

let feed_text (f : V.feed) =
  Printf.sprintf "%d Protein and %d Iron" f.protein f.iron

let planned run known =
  let { nature; attack; defense; _ } = known in
  let ivs =
    Printf.sprintf "Atk IV %s, Def IV %s" (range_text attack)
      (range_text defense)
  in
  match
    V.plan ~base:run.base ~nature ~level:evolution_level ~attack ~defense
  with
  | Feed feed ->
      run.steps.log
        (Printf.sprintf "Tyrogue: %s: %s make Atk equal Def at Lv %d." ivs
           (feed_text feed) evolution_level);
      Ok feed
  | Never_equal ->
      fail ~repeats:true "vitamins_cannot"
        "%s: no Protein or Iron makes Atk equal Def at Lv %d; it needs EVs \
         from battles"
        ivs evolution_level
  | Ivs_unsure ->
      fail ~repeats:true "ivs_unsure"
        "%s: no one feed is right for all of them; take a Tyrogue at a lower \
         level, whose stats are read at more levels"
        ivs

type vitamin = { item : string; count : int; held : int }

(* What the bag lacks; a kind not needed was not counted, so not named. *)
let shortage vitamins =
  List.filter (fun v -> v.count > 0) vitamins
  |> List.map (fun v ->
         Printf.sprintf "%d %s needed, %d in the bag" v.count v.item v.held)
  |> String.concat "; "

(* The bag's count of each kind to give. *)
let vitamins run (feed : V.feed) =
  let held item count =
    if count = 0 then Ok { item; count; held = 0 }
    else
      let* held = counted run item in
      Ok { item; count; held }
  in
  let* protein = held "protein" feed.protein in
  let* iron = held "iron" feed.iron in
  if protein.held < protein.count || iron.held < iron.count then
    fail ~repeats:true "vitamins_short" "%s" (shortage [ protein; iron ])
  else Ok (protein, iron)

(* The summary at Lv 19 after the vitamins given so far. *)
let check_fed run known feed =
  let* level, nature, stats = read_tyrogue run in
  let { attack; defense; _ } = known in
  if
    level = last_level && nature = known.nature
    && V.fits ~base:run.base ~nature ~level ~attack ~defense feed stats
  then Ok ()
  else
    fail "stats_inconsistent" "Lv %d, Atk %d, Def %d do not fit %s" level
      stats.atk stats.def (feed_text feed)

(* [count] of one vitamin; [fed] is the feed after so many of them. *)
let give run known vitamin ~fed =
  let rec go given =
    if given >= vitamin.count then Ok ()
    else
      let* () = run.steps.use_vitamin ~slot:run.slot vitamin.item in
      let* () = check_fed run known (fed (given + 1)) in
      go (given + 1)
  in
  let* () = go 0 in
  if vitamin.count = 0 then Ok ()
  else
    let* left = counted run vitamin.item in
    if left = vitamin.held - vitamin.count then Ok ()
    else
      fail "vitamin_not_used" "%d %s left of %d after giving %d" left
        vitamin.item vitamin.held vitamin.count

let feed_vitamins run known (feed : V.feed) =
  let* protein, iron = vitamins run feed in
  let* () =
    give run known protein ~fed:(fun protein -> { V.none with protein })
  in
  give run known iron ~fed:(fun iron -> { feed with iron })

let run steps ~base ~slot =
  let run = { steps; base; slot } in
  let* known = known_of run in
  if known.level > last_level then
    fail ~repeats:true "level_too_high" "it is Lv %d: its IVs are read below %d"
      known.level evolution_level
  else
    let* () = enough_candies run known in
    let* known = to_last_level run known in
    let* feed = planned run known in
    let* () = feed_vitamins run known feed in
    let* () = steps.use_candy ~slot ~evolve:true in
    let* _ = read_species run hitmontop in
    steps.log "Tyrogue: evolved into a shiny Hitmontop.";
    Ok ()

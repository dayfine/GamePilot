(* Tyrogue_evolution on a fake Tyrogue with its own IVs, nature, level and
   vitamins given, and a bag: which vitamins it gets, that it evolves with
   equal stats, and that every stop leaves it a Tyrogue below Lv 20. The
   vitamins' arithmetic is checked over every nature and IV pair. *)

open OUnit2
open Matchers
open Frlg_actions
module B = Frlg_rng.Base_stats
module F = Pokemon_engine.Failure
module V = Equal_stats_vitamins
module T = Tyrogue_evolution

let base : B.stats =
  { hp = 35; atk = 35; def = 35; spa = 35; spd = 35; spe = 35 }

let hardy = 0
let lonely = 1

(* The game's own Attack or Defense: EVs a quarter each, then the nature. *)
let stats ~nature ~level (atk_iv, def_iv) (atk_ev, def_ev) =
  let raw iv ev = (((2 * 35) + iv + (ev / 4)) * level / 100) + 5 in
  let up = nature / 5 and down = nature mod 5 in
  let natured index n =
    if up = down then n
    else if up = index then n * 110 / 100
    else if down = index then n * 90 / 100
    else n
  in
  (natured 0 (raw atk_iv atk_ev), natured 1 (raw def_iv def_ev))

type fake = {
  nature : int;
  ivs : int * int;
  shiny : bool;
  mutable species : string;
  mutable level : int;
  mutable evs : int * int;
  mutable bag : (string * int) list;
  mutable trace : string list;
  misread_at : int;  (** The level whose Attack reads 30 too high. *)
  loses_vitamin : bool;  (** A vitamin's presses do nothing. *)
}

let tyrogue ?(nature = hardy) ?(shiny = true) ?(species = "tyrogue")
    ?(level = 5) ?(evs = (0, 0)) ?(candies = 20) ?(vitamins = 10)
    ?(misread_at = 0) ?(loses_vitamin = false) ivs =
  {
    nature;
    ivs;
    shiny;
    species;
    level;
    evs;
    bag = [ ("rare-candy", candies); ("protein", vitamins); ("iron", vitamins) ];
    trace = [];
    misread_at;
    loses_vitamin;
  }

let observation t : Frlg_rng.Rng_miss_search.observation =
  let atk, def = stats ~nature:t.nature ~level:t.level t.ivs t.evs in
  let atk = if t.level = t.misread_at then atk + 30 else atk in
  let other = B.compute_stats ~base ~nature:t.nature ~level:t.level in
  let ivs : Frlg_rng.Pokemon_generation.ivs =
    { hp = 9; attack = 9; defense = 9; spatk = 9; spdef = 9; speed = 9 }
  in
  {
    nature = Some t.nature;
    gender = Male;
    level = t.level;
    stats = Some { (other ~ivs) with atk; def };
  }

let take t item =
  let n = List.assoc item t.bag in
  t.bag <- (item, n - 1) :: List.remove_assoc item t.bag

let candy t ~evolve =
  t.trace <- (if evolve then "last candy" else "candy") :: t.trace;
  take t "rare-candy";
  t.level <- t.level + 1;
  if evolve && t.level >= 20 then
    let atk, def = stats ~nature:t.nature ~level:t.level t.ivs t.evs in
    t.species <-
      (if atk > def then "hitmonlee"
       else if atk < def then "hitmonchan"
       else "hitmontop")

let vitamin t item =
  t.trace <- item :: t.trace;
  if not t.loses_vitamin then (
    take t item;
    let atk, def = t.evs in
    t.evs <- (if item = "protein" then (atk + 10, def) else (atk, def + 10)))

let game_steps t : T.game_steps =
  {
    read_summary =
      (fun ~slot:_ ->
        Ok
          (Some
             {
               species = Some t.species;
               shiny = t.shiny;
               observation = observation t;
             }));
    count_item = (fun item -> Ok (List.assoc_opt item t.bag));
    use_candy = (fun ~slot:_ ~evolve -> Ok (candy t ~evolve));
    use_vitamin = (fun ~slot:_ item -> Ok (vitamin t item));
    log = ignore;
  }

let run t = T.run (game_steps t) ~base ~slot:6
let text = equal_to ~printer:Fun.id
let number = equal_to ~printer:string_of_int
let given t item = List.length (List.filter (( = ) item) t.trace)

let evolves name t ~protein ~iron =
  name >:: fun _ ->
  assert_that (run t) is_ok;
  assert_that t.species (text "hitmontop");
  assert_that (given t "protein") (number protein);
  assert_that (given t "iron") (number iron)

(* The stop's cause, the Tyrogue still one, and the vitamins it was given. *)
let stops ?(vitamins = 0) name t code =
  name >:: fun _ ->
  assert_that (run t)
    (is_error_and_holds (field (fun (c : F.cause) -> c.code) (text code)));
  assert_that (given t "last candy") (number 0);
  assert_that (given t "protein" + given t "iron") (number vitamins)

let evolving =
  [
    evolves "equal IVs: no vitamin" (tyrogue (12, 12)) ~protein:0 ~iron:0;
    evolves "Attack below: Protein" (tyrogue (0, 20)) ~protein:8 ~iron:0;
    evolves "Defense below: Iron" (tyrogue (20, 0)) ~protein:0 ~iron:8;
  ]

let stopping =
  [
    stops "another species"
      (tyrogue ~species:"hitmonlee" (3, 3))
      "species_wrong";
    stops "no shiny star" (tyrogue ~shiny:false (3, 3)) "not_shiny";
    stops "Lv 20 already" (tyrogue ~level:20 (3, 3)) "level_too_high";
    stops "too few candies for Lv 20, none used"
      (tyrogue ~candies:14 (3, 3))
      "out_of_candies";
    stops "a misread on the way"
      (tyrogue ~misread_at:12 (3, 3))
      "stats_inconsistent";
    stops "EVs from battles"
      (tyrogue ~evs:(252, 0) (31, 3))
      "stats_inconsistent";
    stops "vitamins cannot" (tyrogue ~nature:lonely (31, 0)) "vitamins_cannot";
    stops "the bag short of Iron" (tyrogue ~vitamins:7 (20, 0)) "vitamins_short";
    stops "Lv 19 already, its IVs too open for one feed"
      (tyrogue ~level:19 (12, 12))
      "ivs_unsure";
    stops "a Protein not used, no stat showing it" ~vitamins:1
      (tyrogue ~loses_vitamin:true (4, 6))
      "vitamin_not_used";
    stops "Proteins not used, seen in the Attack" ~vitamins:2
      (tyrogue ~loses_vitamin:true (0, 20))
      "stats_inconsistent";
  ]

let every_iv = List.init 32 Fun.id
let exact iv : V.range = { low = iv; high = iv }

(* How many of the 32 x 32 IV pairs of every nature end each way at Lv 20,
   each feed checked against the game's own sum. *)
let counts () =
  let tally (none, fed, never) (nature, a, d) =
    match
      V.plan ~base ~nature ~level:20 ~attack:(exact a) ~defense:(exact d)
    with
    | Feed { protein; iron } ->
        let atk, def =
          stats ~nature ~level:20 (a, d) (protein * 10, iron * 10)
        in
        assert_that atk (number def);
        if protein + iron = 0 then (none + 1, fed, never)
        else (none, fed + 1, never)
    | Never_equal -> (none, fed, never + 1)
    | Ivs_unsure -> assert_failure "one IV pair is never unsure"
  in
  List.concat_map
    (fun nature ->
      List.concat_map
        (fun a -> List.map (fun d -> (nature, a, d)) every_iv)
        every_iv)
    (List.init 25 Fun.id)
  |> List.fold_left tally (0, 0, 0)

let triple =
  equal_to ~printer:(fun (a, b, c) -> Printf.sprintf "%d, %d, %d" a b c)

let arithmetic =
  [
    ( "of 25,600: equal already, equal with vitamins, never" >:: fun _ ->
      assert_that (counts ()) (triple (2934, 19806, 2860)) );
    ( "an IV range no one feed fits is unsure" >:: fun _ ->
      let unsure =
        V.plan ~base ~nature:hardy ~level:20 ~attack:{ low = 0; high = 31 }
          ~defense:(exact 0)
      in
      assert_that (unsure = Ivs_unsure) (equal_to ~printer:string_of_bool true)
    );
  ]

let () =
  run_test_tt_main ("Tyrogue evolution" >::: evolving @ stopping @ arithmetic)

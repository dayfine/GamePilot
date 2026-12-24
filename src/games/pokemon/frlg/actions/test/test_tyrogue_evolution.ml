(* Tyrogue_evolution on a fake Tyrogue with its own IVs, nature, level and
   vitamins given, a bag, and one thing that goes wrong: which vitamins it
   gets, that it evolves with equal stats, and all it was fed before each stop.
   The vitamins' arithmetic is checked over every nature and IV pair. *)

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

(* What it is fed, in order. *)
type fed = Candy | Last_candy | Protein | Iron

let fed_name = function
  | Candy -> "candy"
  | Last_candy -> "last candy"
  | Protein -> "protein"
  | Iron -> "iron"

(* What goes wrong in the game or its reading; a level is the Tyrogue's. *)
type fault =
  | Attack_misread_at of int  (** Its Attack reads 30 too high. *)
  | Summary_unread_at of int
  | Stats_unread_at of int
  | Star_unseen_at of int
  | Candy_lost_at of int  (** A candy's presses do nothing. *)
  | Vitamins_lost  (** A vitamin's presses do nothing. *)
  | Count_unread of string  (** This item's count in the bag. *)
  | Evolves_into of string  (** Whatever its stats. *)

type fake = {
  nature : int;
  ivs : int * int;
  shiny : bool;
  mutable species : string;
  mutable level : int;
  mutable evs : int * int;
  mutable bag : (string * int) list;
  mutable trace : fed list;  (** The last first. *)
  fault : fault option;
}

let tyrogue ?(nature = hardy) ?(shiny = true) ?(species = "tyrogue")
    ?(level = 5) ?(evs = (0, 0)) ?(candies = 20) ?(vitamins = 10) ?fault ivs =
  {
    nature;
    ivs;
    shiny;
    species;
    level;
    evs;
    bag = [ ("rare-candy", candies); ("protein", vitamins); ("iron", vitamins) ];
    trace = [];
    fault;
  }

let faulty t fault = t.fault = Some fault

let observation t : Frlg_rng.Rng_miss_search.observation =
  let atk, def = stats ~nature:t.nature ~level:t.level t.ivs t.evs in
  let atk = if faulty t (Attack_misread_at t.level) then atk + 30 else atk in
  let other = B.compute_stats ~base ~nature:t.nature ~level:t.level in
  let ivs : Frlg_rng.Pokemon_generation.ivs =
    { hp = 9; attack = 9; defense = 9; spatk = 9; spdef = 9; speed = 9 }
  in
  {
    nature = Some t.nature;
    gender = Male;
    level = t.level;
    stats =
      (if faulty t (Stats_unread_at t.level) then None
       else Some { (other ~ivs) with atk; def });
  }

let take t item =
  let n = List.assoc item t.bag in
  t.bag <- (item, n - 1) :: List.remove_assoc item t.bag

let evolved t =
  let atk, def = stats ~nature:t.nature ~level:t.level t.ivs t.evs in
  match t.fault with
  | Some (Evolves_into species) -> species
  | _ when atk > def -> "hitmonlee"
  | _ when atk < def -> "hitmonchan"
  | _ -> "hitmontop"

let candy t ~evolve =
  t.trace <- (if evolve then Last_candy else Candy) :: t.trace;
  if not (faulty t (Candy_lost_at t.level)) then (
    take t "rare-candy";
    t.level <- t.level + 1;
    if evolve && t.level >= 20 then t.species <- evolved t)

let vitamin t item =
  t.trace <- (if item = "protein" then Protein else Iron) :: t.trace;
  if not (faulty t Vitamins_lost) then (
    take t item;
    let atk, def = t.evs in
    t.evs <- (if item = "protein" then (atk + 10, def) else (atk, def + 10)))

let summary t : T.reading option =
  if faulty t (Summary_unread_at t.level) then None
  else
    Some
      {
        species = Some t.species;
        shiny = t.shiny && not (faulty t (Star_unseen_at t.level));
        observation = observation t;
      }

let count t item =
  if faulty t (Count_unread item) then None else List.assoc_opt item t.bag

let game_steps t : T.game_steps =
  {
    read_summary = (fun ~slot:_ -> Ok (summary t));
    count_item = (fun item -> Ok (count t item));
    use_candy = (fun ~slot:_ ~evolve -> Ok (candy t ~evolve));
    use_vitamin = (fun ~slot:_ item -> Ok (vitamin t item));
    log = ignore;
  }

let run t = T.run (game_steps t) ~base ~slot:6
let text = equal_to ~printer:Fun.id
let number = equal_to ~printer:string_of_int

let feeding =
  equal_to ~printer:(fun fed -> String.concat ", " (List.map fed_name fed))

let times n fed = List.init n (Fun.const fed)

(* A Lv 5 Tyrogue's candies to Lv 19. *)
let to_lv_19 = times 14 Candy

let evolves name t ~vitamins =
  name >:: fun _ ->
  assert_that (run t) is_ok;
  assert_that t.species (text "hitmontop");
  assert_that (List.rev t.trace)
    (feeding (to_lv_19 @ vitamins @ [ Last_candy ]))

(* The stop's cause, and all it was fed: nothing more after the stop. *)
let stops name t code ~fed =
  name >:: fun _ ->
  assert_that (run t)
    (is_error_and_holds (field (fun (c : F.cause) -> c.code) (text code)));
  assert_that (List.rev t.trace) (feeding fed)

let says name t detail =
  name >:: fun _ ->
  assert_that (run t)
    (is_error_and_holds (field (fun (c : F.cause) -> c.detail) (text detail)))

let evolving =
  [
    evolves "equal IVs: no vitamin" (tyrogue (12, 12)) ~vitamins:[];
    evolves "Attack below: Protein"
      (tyrogue (0, 20))
      ~vitamins:(times 8 Protein);
    evolves "Defense below: Iron" (tyrogue (20, 0)) ~vitamins:(times 8 Iron);
  ]

(* The member or the bag is not what the program can work with. *)
let refusing =
  [
    stops "another species"
      (tyrogue ~species:"hitmonlee" (3, 3))
      "species_wrong" ~fed:[];
    stops "no shiny star" (tyrogue ~shiny:false (3, 3)) "not_shiny" ~fed:[];
    stops "Lv 20 already" (tyrogue ~level:20 (3, 3)) "level_too_high" ~fed:[];
    stops "too few candies for Lv 20"
      (tyrogue ~candies:14 (3, 3))
      "out_of_candies" ~fed:[];
    stops "EVs from battles"
      (tyrogue ~evs:(252, 0) (31, 3))
      "stats_inconsistent" ~fed:[];
    stops "vitamins cannot"
      (tyrogue ~nature:lonely (31, 0))
      "vitamins_cannot" ~fed:to_lv_19;
    stops "Lv 19 already, its IVs too open for one feed"
      (tyrogue ~level:19 (12, 12))
      "ivs_unsure" ~fed:[];
    stops "the bag short of Iron"
      (tyrogue ~vitamins:7 (20, 0))
      "vitamins_short" ~fed:to_lv_19;
    says "short of Iron: the Protein, not needed, is not named"
      (tyrogue ~vitamins:7 (20, 0))
      "8 iron needed, 7 in the bag";
  ]

(* A screen does not read, or reads wrong. *)
let misreading =
  [
    stops "the first summary unread"
      (tyrogue ~fault:(Summary_unread_at 5) (3, 3))
      "stats_unread" ~fed:[];
    stops "a summary unread on the way"
      (tyrogue ~fault:(Summary_unread_at 12) (3, 3))
      "stats_unread" ~fed:(times 7 Candy);
    stops "stats unread on the way"
      (tyrogue ~fault:(Stats_unread_at 12) (3, 3))
      "stats_unread" ~fed:(times 7 Candy);
    stops "an Attack misread on the way"
      (tyrogue ~fault:(Attack_misread_at 12) (3, 3))
      "stats_inconsistent" ~fed:(times 7 Candy);
    stops "the star unseen at Lv 19"
      (tyrogue ~fault:(Star_unseen_at 19) (3, 3))
      "not_shiny" ~fed:to_lv_19;
    stops "the candies' count unread"
      (tyrogue ~fault:(Count_unread "rare-candy") (3, 3))
      "bag_unread" ~fed:[];
    stops "the Proteins' count unread"
      (tyrogue ~fault:(Count_unread "protein") (0, 20))
      "bag_unread" ~fed:to_lv_19;
  ]

(* An item does nothing, or the last candy does something else. *)
let misfeeding =
  [
    stops "a candy not used, its level the same"
      (tyrogue ~fault:(Candy_lost_at 12) (3, 3))
      "level_wrong" ~fed:(times 8 Candy);
    stops "a Protein not used, no stat showing it"
      (tyrogue ~fault:Vitamins_lost (4, 6))
      "vitamin_not_used" ~fed:(to_lv_19 @ [ Protein ]);
    stops "Proteins not used, seen in the Attack"
      (tyrogue ~fault:Vitamins_lost (0, 20))
      "stats_inconsistent"
      ~fed:(to_lv_19 @ times 2 Protein);
    stops "the last candy gives another species"
      (tyrogue ~fault:(Evolves_into "hitmonlee") (12, 12))
      "species_wrong"
      ~fed:(to_lv_19 @ [ Last_candy ]);
    stops "the last candy leaves no star"
      (tyrogue ~fault:(Star_unseen_at 20) (12, 12))
      "not_shiny"
      ~fed:(to_lv_19 @ [ Last_candy ]);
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
  run_test_tt_main
    ("Tyrogue evolution"
    >::: evolving @ refusing @ misreading @ misfeeding @ arithmetic)

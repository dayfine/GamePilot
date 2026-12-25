(* The [target] run option of frlg.gift_rng and frlg.static_rng, read by their
   plans' actions through "species_option" (Gift_rng.decode,
   Static_rng.decode), with the run's options checked against each program's
   declaration, as a run's are: [target] given, or not given at all (the plan's
   species), and each program refusing the other's kind. Also the seed table
   static_rng's own plan leaves to the backend. *)

open OUnit2
open Matchers
open Frlg_actions

type dialog = Gift_dialog.t =
  | Prize_counter
  | Dojo_ball
  | Fossil_scientist
  | Eevee_ball
  | Lapras_gift
  | Starter_ball
[@@deriving show]

type trigger = Static_encounter_presses.trigger =
  | Talk
  | Poke_flute
  | Walk_up
  | Talk_then_a
  | Give_sapphire
[@@deriving show]

(* Re-declared so [ppx_test_matcher] derives [match_plan]. *)
type plan = Gift_rng.plan = {
  species : string;
  dialog : dialog;
  prize_row : int;
  tid : int;
  sid : int;
  seeds : string;
  boot_offset_ms : int;
  seed_shift : int;
  ingame_offset : int;
  frame_model : string;
  min_advance : int;
  max_advance : int;
  attempts : int;
  max_rare_candies : int;
  min_seed_ms : int;
}
[@@deriving test_matcher]

let obj json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let checked program pairs =
  Program_registry.check_options (Program_registry.find program) pairs

let options program pairs = Result.get_ok (checked program pairs)

let fallback : Wild_rng_plan.trainer_ids =
  { tid = Some 12345; sid = Some 54321 }

let gift_args = {|{"species": "hitmonchan", "species_option": "target"}|}

let decode_gift pairs json =
  Gift_rng.decode ~options:(options "frlg.gift_rng" pairs) ~fallback (obj json)

let is_gift ?(prize_row = 0) ~species ~dialog () =
  is_ok_and_holds
    (match_plan ~species:(equal_to species)
       ~dialog:(equal_to ~printer:show_dialog dialog)
       ~prize_row:(equal_to ~printer:string_of_int prize_row)
       ~tid:__ ~sid:__ ~seeds:__ ~boot_offset_ms:__ ~seed_shift:__
       ~ingame_offset:__ ~frame_model:__ ~min_advance:__ ~max_advance:__
       ~attempts:__ ~max_rare_candies:__ ~min_seed_ms:__)

let cause_text r = Result.map_error Pokemon_engine.Failure.cause_to_string r

let decode_tests =
  [
    ( "gift_rng: target=omanyte claims the fossil scientist's gift" >:: fun _ ->
      assert_that
        (decode_gift [ ("target", "omanyte") ] gift_args)
        (is_gift ~species:"omanyte" ~dialog:Fossil_scientist ()) );
    ( "gift_rng: target=porygon claims prize row 4 at the counter" >:: fun _ ->
      assert_that
        (decode_gift [ ("target", "porygon") ] gift_args)
        (is_gift ~prize_row:4 ~species:"porygon" ~dialog:Prize_counter ()) );
    ( "gift_rng: no target given: the plan's species" >:: fun _ ->
      assert_that (decode_gift [] gift_args)
        (is_gift ~species:"hitmonchan" ~dialog:Dojo_ball ()) );
    ( "gift_rng: target=zapdos is not one of the program's targets" >:: fun _ ->
      assert_that
        (checked "frlg.gift_rng" [ ("target", "zapdos") ])
        (is_error_and_holds (contains_substring "zapdos")) );
    ( "gift_rng: a plan's dialog needs no prize_row" >:: fun _ ->
      assert_that
        (decode_gift [] {|{"species": "hitmonlee", "dialog": "dojo_ball"}|})
        (is_gift ~species:"hitmonlee" ~dialog:Dojo_ball ()) );
    ( "gift_rng: an unknown dialog is refused" >:: fun _ ->
      assert_that
        (cause_text
           (decode_gift [] {|{"species": "hitmonlee", "dialog": "ball"}|}))
        (is_error_and_holds (contains_substring "dialog is ball")) );
    ( "gift_rng: without species_option, the target option is not read"
    >:: fun _ ->
      assert_that
        (decode_gift
           [ ("target", "omanyte") ]
           {|{"species": "scyther", "prize_row": 3}|})
        (is_ok_and_holds
           (all_of
              [
                field (fun (p : plan) -> p.species) (equal_to "scyther");
                field
                  (fun (p : plan) -> p.dialog)
                  (equal_to ~printer:show_dialog Prize_counter);
              ])) );
  ]

let static_args = {|{"species": "zapdos", "species_option": "target"}|}

let decode_static pairs =
  Static_rng.decode
    ~options:(options "frlg.static_rng" pairs)
    ~fallback (obj static_args)

let static_tests =
  [
    ( "static_rng: target=snorlax takes the Poke Flute trigger" >:: fun _ ->
      assert_that
        (decode_static [ ("target", "snorlax") ])
        (is_ok_and_holds
           (all_of
              [
                field
                  (fun (p : Static_rng.plan) -> p.species)
                  (equal_to "snorlax");
                field
                  (fun (p : Static_rng.plan) -> p.trigger)
                  (equal_to ~printer:show_trigger Poke_flute);
              ])) );
    ( "static_rng: no target given: the plan's zapdos, talked to" >:: fun _ ->
      assert_that (decode_static [])
        (is_ok_and_holds
           (all_of
              [
                field
                  (fun (p : Static_rng.plan) -> p.species)
                  (equal_to "zapdos");
                field
                  (fun (p : Static_rng.plan) -> p.trigger)
                  (equal_to ~printer:show_trigger Talk);
              ])) );
    ( "static_rng: target=hitmonchan is not one of the program's targets"
    >:: fun _ ->
      assert_that
        (checked "frlg.static_rng" [ ("target", "hitmonchan") ])
        (is_error_and_holds (contains_substring "hitmonchan")) );
    ( "static_rng: an unknown plan species is refused, naming the targets"
    >:: fun _ ->
      assert_that
        (cause_text
           (Static_rng.decode ~fallback
              (obj {|{"species": "lapras", "species_option": "target"}|})))
        (is_error_and_holds (contains_substring "articuno, zapdos")) );
  ]

(* 01-static-rng's own hunt, as a run on [frame_model]'s backend reads it. *)
let static_plan_seeds frame_model =
  let open Yojson.Safe.Util in
  "src/games/pokemon/frlg/programs/static_rng/plans/01-static-rng.plan.json"
  |> Repo_io.Repo_files.read_json |> Result.get_ok |> member "checkpoint"
  |> member "events" |> to_list
  |> List.find (fun e -> member "id" e = `String "static_rng")
  |> member "args" |> Json_field.as_object "" |> Result.get_ok
  |> Static_rng.decode ~fallback ~default_frame_model:frame_model
  |> Result.map (fun (p : Static_rng.plan) -> p.seeds)
  |> cause_text

let seed_table_tests =
  let reads name frame_model table =
    name >:: fun _ ->
    assert_that
      (static_plan_seeds frame_model)
      (is_ok_and_holds (equal_to ~printer:Fun.id table))
  in
  [
    reads "static_rng: 01's hunt on the Switch reads the Switch's seed table"
      "switch" "rng_seeds_switch_fr_eng.json";
    reads "static_rng: 01's hunt on mGBA reads mGBA's seed table" "mgba"
      "rng_seeds_mgba_sevii_save.json";
  ]

let is_fossil pairs =
  Fossil_revival.is_fossil_target (options "frlg.gift_rng" pairs)

let fossil_tests =
  [
    ( "target_not_fossil: target=omanyte is a fossil" >:: fun _ ->
      assert_that (is_fossil [ ("target", "omanyte") ]) (equal_to true) );
    ( "target_not_fossil: target=hitmonchan is no fossil" >:: fun _ ->
      assert_that (is_fossil [ ("target", "hitmonchan") ]) (equal_to false) );
    ( "target_not_fossil: no target given is no fossil (the plan's hitmonchan)"
    >:: fun _ -> assert_that (is_fossil []) (equal_to false) );
  ]

let () =
  run_test_tt_main
    ("rng target options"
    >::: decode_tests @ static_tests @ seed_table_tests @ fossil_tests)

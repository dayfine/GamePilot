(* Unit tests for the gift dialogs (Gift_dialog), the static targets table
   (Static_targets) and the [target] run option the frlg.static_rng plans read
   through "species_option" (Gift_rng.decode, Static_rng.decode). The waits are
   the fork's (PokemonFRLG_BlindNavigation.cpp): each dialog's timed A starts
   [ingame_delay_ms] after the save's 4000 ms of loading and recap. *)

open OUnit2
open Matchers
open Frlg_actions
module T = Frlg_rng.Rng_timings

type dialog = Gift_dialog.t =
  | Prize_counter
  | Dojo_ball
  | Fossil_scientist
  | Eevee_ball
  | Lapras_gift
[@@deriving show]

type trigger = Static_encounter_presses.trigger = Talk | Poke_flute
[@@deriving show]

type how = Static_targets.how = Encounter of trigger | Gift of dialog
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
}
[@@deriving test_matcher]

let command_text = function
  | Wire.Wait { wait_ms } -> Printf.sprintf "wait %d" wait_ms
  | Wire.Press { buttons; hold_ms; cooldown_ms; _ } ->
      Printf.sprintf "%s %d/%d"
        (String.concat "+" (List.map Wire.string_of_button buttons))
        hold_ms cooldown_ms

let is_command c = equal_to ~printer:command_text c
let wait ms = Wire.Wait { wait_ms = ms }
let a ~release = Menu_input.hold ~hold_ms:200 ~cooldown_ms:release Wire.A
let save_load_ms = 4000

let timings ingame_delay_ms : T.t =
  {
    seed_delay_ms = 33033;
    csf_delay_ms = 3348;
    recap_delay_ms = 1450;
    teachy_delay_ms = 0;
    ingame_delay_ms;
  }

let duration = function
  | Wire.Wait { wait_ms } -> wait_ms
  | Wire.Press { hold_ms; cooldown_ms; _ } -> hold_ms + cooldown_ms

(* When the timed A (the last press) starts, counted from the save's load:
   the 4000 ms the fixed durations count for it, then every press before. *)
let timed_a_start presses =
  match List.rev presses with
  | [] -> 0
  | _ :: before ->
      save_load_ms + List.fold_left ( + ) 0 (List.map duration before)

let dialog_presses d ms = Gift_dialog.presses d ~prize_row:0 (timings ms)

let presses_tests =
  [
    ( "dojo ball: the recap's lead, talk, then YES at the in-game delay"
    >:: fun _ ->
      assert_that
        (dialog_presses Dojo_ball 10000)
        (elements_are
           [
             is_command (wait 3800);
             is_command (a ~release:2000);
             is_command (a ~release:1800);
           ]) );
    ( "fossil scientist: talk, A on the first page, the A that closes the second"
    >:: fun _ ->
      assert_that
        (dialog_presses Fossil_scientist 9700)
        (elements_are
           [
             is_command (wait 2000);
             is_command (a ~release:1300);
             is_command (a ~release:2000);
             is_command (a ~release:2800);
           ]) );
    ( "a short wait: no lead, the 2 s before the timed A all kept" >:: fun _ ->
      assert_that
        (dialog_presses Dojo_ball 6200)
        (elements_are
           [ is_command (a ~release:2000); is_command (a ~release:1800) ]) );
    ( "eevee ball: a plain wait, then A on the ball" >:: fun _ ->
      assert_that
        (dialog_presses Eevee_ball 9000)
        (elements_are [ is_command (wait 5000); is_command (a ~release:3800) ])
    );
    ( "lapras: talk, two pages, then the A that closes the last" >:: fun _ ->
      assert_that
        (dialog_presses Lapras_gift 12000)
        (elements_are
           [
             is_command (wait 2800);
             is_command (a ~release:1300);
             is_command (a ~release:1300);
             is_command (a ~release:2000);
             is_command (a ~release:3800);
           ]) );
  ]

let lands_on_delay d =
  Gift_dialog.to_string d >:: fun _ ->
  List.iter
    (fun ms ->
      assert_that
        (timed_a_start (dialog_presses d ms))
        (equal_to ~printer:string_of_int ms))
    [ 9000; 15000; 30000 ]

let timeline_tests =
  [
    "every talk dialog's timed A starts at the in-game delay"
    >::: List.map lands_on_delay
           [ Dojo_ball; Fossil_scientist; Eevee_ball; Lapras_gift ];
    ( "the Game Corner's timed A keeps the fork's 1000 ms past it" >:: fun _ ->
      assert_that
        (timed_a_start
           (Gift_dialog.presses Prize_counter ~prize_row:3 (timings 15000)))
        (equal_to ~printer:string_of_int 16000) );
    ( "dialog names round-trip" >:: fun _ ->
      List.iter
        (fun d ->
          assert_that
            (Gift_dialog.of_string (Gift_dialog.to_string d))
            (is_some_and (equal_to ~printer:show_dialog d)))
        [ Prize_counter; Dojo_ball; Fossil_scientist; Eevee_ball; Lapras_gift ]
    );
  ]

let mgba_timing d advances =
  Gift_dialog.timing d T.mgba ~seed_delay_ms:33033 ~advances
    ~use_teachy_tv:false T.no_calibrations

let timing_tests =
  [
    ( "a dojo gift's in-game wait leaves its fixed presses and 2 s" >:: fun _ ->
      assert_that
        (mgba_timing Dojo_ball 600)
        (is_ok_and_holds
           (field
              (fun (t : T.t) -> t.ingame_delay_ms)
              (ge (module Int_ord) (4200 + 2000)))) );
    ( "too few advances for the fossil's presses: the error names the dialog"
    >:: fun _ ->
      assert_that
        (mgba_timing Fossil_scientist 300)
        (is_error_and_holds (contains_substring "fossil_scientist")) );
    ( "the Game Corner's timing is Rng_timings.gift's" >:: fun _ ->
      assert_that
        (mgba_timing Prize_counter 1500)
        (equal_to
           (T.gift T.mgba ~seed_delay_ms:33033 ~advances:1500
              ~use_teachy_tv:false T.no_calibrations)) );
  ]

let is_target ~how =
  field (fun (t : Static_targets.t) -> t.how) (equal_to ~printer:show_how how)

let targets_tests =
  [
    ( "hitmonchan is the dojo ball's gift" >:: fun _ ->
      assert_that
        (Static_targets.find "hitmonchan")
        (is_some_and (is_target ~how:(Gift Dojo_ball))) );
    ( "omanyte is the fossil scientist's gift" >:: fun _ ->
      assert_that
        (Static_targets.find "omanyte")
        (is_some_and (is_target ~how:(Gift Fossil_scientist))) );
    ( "snorlax is woken by the Poke Flute" >:: fun _ ->
      assert_that
        (Static_targets.find "snorlax")
        (is_some_and (is_target ~how:(Encounter Poke_flute))) );
    ( "the default is a talk encounter" >:: fun _ ->
      assert_that
        (Static_targets.find Static_targets.default_species)
        (is_some_and (is_target ~how:(Encounter Talk))) );
    ( "a gift asked of static_rng names the gift checkpoint" >:: fun _ ->
      assert_that
        (Static_targets.encounter_of ~action:"static_rng" "hitmonchan")
        (is_error_and_holds
           (all_of
              [
                contains_substring "Saffron City Dojo";
                contains_substring "--from 02-gift-rng --to 02-gift-rng";
              ])) );
    ( "an encounter asked of gift_rng names the encounter checkpoint"
    >:: fun _ ->
      assert_that
        (Static_targets.gift_of ~action:"gift_rng" "zapdos")
        (is_error_and_holds (contains_substring "--from 01-static-rng")) );
    ( "an unknown species lists the targets" >:: fun _ ->
      assert_that
        (Static_targets.gift_of ~action:"gift_rng" "mew")
        (is_error_and_holds (contains_substring "hitmonchan, hitmonlee")) );
  ]

let obj json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let options pairs =
  Result.get_ok
    (Run_options.check
       [
         {
           Run_options.key = "target";
           value = Text;
           presence = Optional;
           doc = "the target";
         };
       ]
       pairs)

let fallback : Wild_rng_plan.trainer_ids =
  { tid = Some 12345; sid = Some 54321 }

let gift_args = {|{"species": "hitmonchan", "species_option": "target"}|}

let decode_gift pairs json =
  Gift_rng.decode ~options:(options pairs) ~fallback (obj json)

let is_gift ~species ~dialog =
  is_ok_and_holds
    (match_plan ~species:(equal_to species)
       ~dialog:(equal_to ~printer:show_dialog dialog)
       ~prize_row:(equal_to ~printer:string_of_int 0)
       ~tid:__ ~sid:__ ~seeds:__ ~boot_offset_ms:__ ~seed_shift:__
       ~ingame_offset:__ ~frame_model:__ ~min_advance:__ ~max_advance:__
       ~attempts:__)

let cause_text r = Result.map_error Pokemon_engine.Failure.cause_to_string r

let decode_tests =
  [
    ( "gift_rng: target=omanyte claims the fossil scientist's gift" >:: fun _ ->
      assert_that
        (decode_gift [ ("target", "omanyte") ] gift_args)
        (is_gift ~species:"omanyte" ~dialog:Fossil_scientist) );
    ( "gift_rng: no target given: the plan's species" >:: fun _ ->
      assert_that (decode_gift [] gift_args)
        (is_gift ~species:"hitmonchan" ~dialog:Dojo_ball) );
    ( "gift_rng: target=zapdos is refused, naming 01-static-rng" >:: fun _ ->
      assert_that
        (cause_text (decode_gift [ ("target", "zapdos") ] gift_args))
        (is_error_and_holds
           (all_of
              [
                contains_substring "bad_args";
                contains_substring "--from 01-static-rng";
              ])) );
    ( "gift_rng: a plan's dialog needs no prize_row" >:: fun _ ->
      assert_that
        (decode_gift [] {|{"species": "hitmonlee", "dialog": "dojo_ball"}|})
        (is_gift ~species:"hitmonlee" ~dialog:Dojo_ball) );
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
  Static_rng.decode ~options:(options pairs) ~fallback (obj static_args)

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
    ( "static_rng: target=hitmonchan is refused, naming 02-gift-rng" >:: fun _ ->
      assert_that
        (cause_text (decode_static [ ("target", "hitmonchan") ]))
        (is_error_and_holds (contains_substring "--from 02-gift-rng")) );
  ]

let () =
  run_test_tt_main
    ("gift_dialog"
    >::: presses_tests @ timeline_tests @ timing_tests @ targets_tests
         @ decode_tests @ static_tests)

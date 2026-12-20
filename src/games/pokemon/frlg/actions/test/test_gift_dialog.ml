(* Unit tests for the gift dialogs (Gift_dialog), the gift and static targets
   tables (Gift_targets, Static_targets) and each dialog's calibration press
   sequence (Gift_dialog.press_sequence; the store's fallback is tested in
   rng/test/test_gift_calibration.ml); the [target] option's decoding is tested
   with the registry, in program_registry/test/test_rng_target_options.ml. The waits are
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
  | Starter_ball
  | Egg_gentleman
[@@deriving show]

type trigger = Static_encounter_presses.trigger =
  | Talk
  | Poke_flute
  | Walk_up
  | Talk_then_a
  | Give_sapphire
[@@deriving show]

type prize = Gift_targets.prize = { row : int; coins : int } [@@deriving show]

type how = Gift_targets.how = Prize of prize | Dialog of dialog
[@@deriving show]

type press_sequence = Frlg_rng.Press_sequence.t =
  | Wild
  | Super_rod
  | Gift
  | Gift_dojo
  | Gift_fossil
  | Gift_eevee
  | Gift_lapras
  | Gift_starter
  | Gift_egg
  | Static_talk
  | Static_poke_flute
  | Static_walk_up
  | Static_talk_then_a
  | Roamer
[@@deriving show]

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
    ( "starter ball: talk, YES, wait on the last page, its A released 5800 ms"
    >:: fun _ ->
      assert_that
        (dialog_presses Starter_ball 12000)
        (elements_are
           [
             is_command (wait 2800);
             is_command (a ~release:1300);
             is_command (a ~release:1300);
             is_command (a ~release:2000);
             is_command (a ~release:5800);
           ]) );
    ( "egg gentleman: talk, five pages, then the A that closes the last"
    >:: fun _ ->
      assert_that
        (dialog_presses Egg_gentleman 16000)
        (elements_are
           [
             is_command (wait 2300);
             is_command (a ~release:1300);
             is_command (a ~release:1300);
             is_command (a ~release:1300);
             is_command (a ~release:1300);
             is_command (a ~release:1300);
             is_command (a ~release:2000);
             is_command (a ~release:3800);
           ]) );
    ( "starter ball: B mashed 7500 ms, past the nickname and the rival's pick"
    >:: fun _ ->
      assert_that
        (Gift_dialog.mash_ms Starter_ball)
        (equal_to ~printer:string_of_int 7500) );
  ]

let lands_on_delay d =
  Gift_dialog.to_string d >:: fun _ ->
  List.iter
    (fun ms ->
      assert_that
        (timed_a_start (dialog_presses d ms))
        (equal_to ~printer:string_of_int ms))
    (List.filter
       (fun ms ->
         ms >= Gift_dialog.fixed_duration_ms d + Gift_dialog.min_wait_ms d)
       [ 9000; 15000; 30000 ])

let timeline_tests =
  [
    "every talk dialog's timed A starts at the in-game delay"
    >::: List.map lands_on_delay
           [
             Dojo_ball;
             Fossil_scientist;
             Eevee_ball;
             Lapras_gift;
             Starter_ball;
             Egg_gentleman;
           ];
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
        [
          Prize_counter;
          Dojo_ball;
          Fossil_scientist;
          Eevee_ball;
          Lapras_gift;
          Starter_ball;
          Egg_gentleman;
        ] );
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

let is_gift ~how =
  field (fun (t : Gift_targets.t) -> t.how) (equal_to ~printer:show_how how)

let gift species = Option.get (Gift_targets.find species)

let gift_targets_tests =
  [
    ( "hitmonchan is the dojo ball's gift" >:: fun _ ->
      assert_that
        (Gift_targets.find "hitmonchan")
        (is_some_and (is_gift ~how:(Dialog Dojo_ball))) );
    ( "the three starters are starter balls" >:: fun _ ->
      assert_that
        (List.map Gift_targets.find [ "bulbasaur"; "squirtle"; "charmander" ])
        (each (is_some_and (is_gift ~how:(Dialog Starter_ball)))) );
    ( "togepi is the egg gentleman's, an egg" >:: fun _ ->
      assert_that
        (Gift_targets.find "togepi")
        (is_some_and (is_gift ~how:(Dialog Egg_gentleman)));
      assert_that
        (List.filter Gift_dialog.is_egg
           (List.map Gift_targets.dialog Gift_targets.all))
        (elements_are [ equal_to ~printer:show_dialog Egg_gentleman ]) );
    ( "omanyte is the fossil scientist's gift" >:: fun _ ->
      assert_that
        (Gift_targets.find "omanyte")
        (is_some_and (is_gift ~how:(Dialog Fossil_scientist))) );
    ( "dratini is prize row 2 for 2800 coins" >:: fun _ ->
      assert_that
        (Gift_targets.find "dratini")
        (is_some_and (is_gift ~how:(Prize { row = 2; coins = 2800 }))) );
    ( "porygon is prize row 4 for 9999 coins" >:: fun _ ->
      assert_that
        (Gift_targets.find "porygon")
        (is_some_and (is_gift ~how:(Prize { row = 4; coins = 9999 }))) );
    ( "every prize's row is its row in Game_corner's FireRed prizes" >:: fun _ ->
      let prizes =
        List.filter_map
          (fun (t : Gift_targets.t) ->
            match t.how with
            | Prize p -> Some (t.species, p.row)
            | Dialog _ -> None)
          Gift_targets.all
      in
      assert_that prizes
        (equal_to
           (List.mapi (fun row s -> (s, row)) Game_corner.fire_red_prizes)) );
    ( "a prize is claimed at the prize counter on its row" >:: fun _ ->
      assert_that
        ( Gift_targets.dialog (gift "scyther"),
          Gift_targets.prize_row (gift "scyther") )
        (equal_to (Prize_counter, 3)) );
    ( "a dialog gift reads no prize row" >:: fun _ ->
      assert_that
        (Gift_targets.prize_row (gift "lapras"))
        (equal_to ~printer:string_of_int 0) );
    ( "an encounter is not a gift" >:: fun _ ->
      assert_that (Gift_targets.find "zapdos") is_none );
    ( "an unknown species lists the gifts" >:: fun _ ->
      assert_that
        (Gift_targets.of_species "mew")
        (is_error_and_holds (contains_substring "abra, clefairy, dratini")) );
  ]

let has_trigger trigger =
  field
    (fun (t : Static_targets.t) -> t.trigger)
    (equal_to ~printer:show_trigger trigger)

let static_targets_tests =
  [
    ( "snorlax is woken by the Poke Flute" >:: fun _ ->
      assert_that
        (Static_targets.find "snorlax")
        (is_some_and (has_trigger Poke_flute)) );
    ( "ho-oh is started by a step up" >:: fun _ ->
      assert_that
        (Static_targets.find "ho-oh")
        (is_some_and (has_trigger Walk_up)) );
    ( "mewtwo's battle starts on the A after its cry" >:: fun _ ->
      assert_that
        (Static_targets.find "mewtwo")
        (is_some_and (has_trigger Talk_then_a)) );
    ( "lugia and deoxys are talk encounters" >:: fun _ ->
      assert_that
        (List.map Static_targets.find [ "lugia"; "deoxys" ])
        (each (is_some_and (has_trigger Talk))) );
    ( "zapdos is a talk encounter" >:: fun _ ->
      assert_that
        (Static_targets.find "zapdos")
        (is_some_and (has_trigger Talk)) );
    ( "a gift is not a static target" >:: fun _ ->
      assert_that
        (Static_targets.of_species "hitmonchan")
        (is_error_and_holds (contains_substring "articuno, zapdos")) );
  ]

let is_sequence s = equal_to ~printer:show_press_sequence s

let press_sequence_tests =
  [
    ( "the prize counter keeps the stored gift offset" >:: fun _ ->
      assert_that (Gift_dialog.press_sequence Prize_counter) (is_sequence Gift)
    );
    ( "the fossil scientist learns its own offset" >:: fun _ ->
      assert_that
        (Gift_dialog.press_sequence Fossil_scientist)
        (is_sequence Gift_fossil) );
    ( "the dojo ball learns its own offset" >:: fun _ ->
      assert_that (Gift_dialog.press_sequence Dojo_ball) (is_sequence Gift_dojo)
    );
    ( "a starter ball learns its own offset" >:: fun _ ->
      assert_that
        (Gift_dialog.press_sequence Starter_ball)
        (is_sequence Gift_starter) );
    ( "the egg gentleman learns its own offset" >:: fun _ ->
      assert_that
        (Gift_dialog.press_sequence Egg_gentleman)
        (is_sequence Gift_egg) );
  ]

let () =
  run_test_tt_main
    ("gift_dialog"
    >::: presses_tests @ timeline_tests @ timing_tests @ gift_targets_tests
         @ static_targets_tests @ press_sequence_tests)

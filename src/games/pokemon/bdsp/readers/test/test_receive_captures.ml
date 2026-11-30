(* The caught Pokémon's screen (Bdsp_readers.Receive_pokemon_screen) on
   images/receive/, redacted to its two background boxes: console A's
   2026-11-29 frames, every one a screen it must not read as the catch (the
   EXP panels after a catch and after a faint, the caught dialog, Latios
   fainting on the field, the battle Bag), and a synthetic frame of the
   fork's blue; each again with its colours shifted as another capture card
   might show them (fixtures/receive.shifted.probes.jsonl, regen_fixture.sh),
   named <shift>/<image>: each must read as the image itself does.

   Headroom (through the daemon's probe_images, every shift included): the
   console frames' boxes vary far beyond the stddev limit (101 or more, the
   limit 20), and only the left box of the EXP panels and the Bag comes near
   the blue's shares (0.005 to 0.05: the panel's blue cards); their right
   boxes read 0.115 or more off it. The synthetic blue reads 0.045 or less off
   the blue (limit 0.10) at a stddev of 12 or less.

   TODO(test): a console capture of the screen itself, with the nickname
   prompt and with "sent to the Box"; no BDSP catch run has gone past the EXP
   panel yet. *)

open OUnit2
open Matchers
open Bdsp_readers

let fixtures = Image_probe_fixtures.read_image_probes "receive.probes.jsonl"

let shifted =
  Image_probe_fixtures.read_image_probes "receive.shifted.probes.jsonl"

let shown probes =
  let m : Wire.frame = { seq = 1; t_ms = 0.; probes } in
  Receive_pokemon_screen.shown m

let image name = List.assoc ("./" ^ name ^ ".png") fixtures

(* "./<shift>/<image>" to "./<image>". *)
let unshifted image =
  match String.split_on_char '/' image with
  | [ "."; _; file ] -> "./" ^ file
  | _ -> failwith ("no shift in " ^ image)

let case name input expected =
  name >:: fun _ ->
  assert_that (shown (image input)) (equal_to ~printer:string_of_bool expected)

let shifted_case (image, probes) =
  let expected = shown (List.assoc (unshifted image) fixtures) in
  "shifted: " ^ image >:: fun _ ->
  assert_that (shown probes) (equal_to ~printer:string_of_bool expected)

(* A flat grey passes the fork's 0.15 share distance (0.142 away); ours must
   not take it for the blue. *)
let grey_case =
  "a flat grey is not the blue" >:: fun _ ->
  let grey =
    Wire.Color_stats
      {
        mean = { Wire.r = 128.; g = 128.; b = 128. };
        stddev = { Wire.r = 1.; g = 1.; b = 1. };
      }
  in
  assert_that
    (shown [ ("bdsp_receive_left", grey); ("bdsp_receive_right", grey) ])
    (equal_to ~printer:string_of_bool false)

let () =
  run_test_tt_main
    ("receive_captures"
    >::: [
           case "the EXP panel after the Latias catch" "exp-panel-latias-caught"
             false;
           case "the EXP panel after Latios fainted" "exp-panel-latios-fainted"
             false;
           case "the caught dialog, the ball on the field"
             "caught-dialog-latias" false;
           case "Latios fainting on the field" "field-latios-fainting" false;
           case "the battle Bag beside the party list" "bag-party-list" false;
           case "the fork's blue (synthetic)" "synthetic-receive-blue" true;
           grey_case;
         ]
         @ List.map shifted_case shifted)

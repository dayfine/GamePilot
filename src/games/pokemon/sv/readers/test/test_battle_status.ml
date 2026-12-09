(* Battle_status on console A's run frames (640 wide) at the action menu of
   Atticus's battle, 2026-12-09, images/battle-status, each redacted to the
   probed boxes: Scarlet in Traditional Chinese (05.21) and Violet in English
   (99.81, whose "POISONED" fills the badge), the lead poisoned at green,
   orange and red HP, some with the Starmobile behind; and with no status
   (Skeledirge, Fletchinder with a purple Muk behind the card, Kirlia, Raboot,
   the Starmobile behind) or no card (the field). Each frame with its colours
   shifted as another capture card might show it
   (fixtures/battle-status.shifted.probes.jsonl, regen_fixture.sh), named
   <shift>/<frame>, reads as the frame itself. The badge's headroom against
   the reader's limit is printed. *)

open OUnit2
open Matchers
open Sv_readers

let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)

let expected =
  [
    ("violet-poisoned-green-hp-a", true);
    ("violet-poisoned-green-hp-b", true);
    ("violet-poisoned-green-hp-c", true);
    ("violet-poisoned-orange-hp-a", true);
    ("violet-poisoned-orange-hp-b", true);
    ("violet-poisoned-orange-hp-c", true);
    ("violet-poisoned-red-hp-a", true);
    ("violet-poisoned-red-hp-b", true);
    ("scarlet-poisoned-green-hp-a", true);
    ("scarlet-poisoned-green-hp-b", true);
    ("scarlet-poisoned-green-hp-starmobile", true);
    ("scarlet-poisoned-orange-hp-a", true);
    ("scarlet-poisoned-orange-hp-b", true);
    ("scarlet-poisoned-red-hp-a", true);
    ("scarlet-poisoned-red-hp-b", true);
    ("scarlet-poisoned-red-hp-starmobile", true);
    ("violet-clean-skeledirge", false);
    ("violet-clean-fletchinder", false);
    ("violet-clean-fletchinder-muk-behind", false);
    ("violet-clean-kirlia", false);
    ("violet-no-card-field", false);
    ("scarlet-clean-skeledirge", false);
    ("scarlet-clean-fletchinder", false);
    ("scarlet-clean-raboot", false);
    ("scarlet-clean-orange-hp", false);
    ("scarlet-clean-starmobile-behind", false);
    ("scarlet-no-card-field", false);
  ]

let frames = fixture "battle-status"
let shifted = fixture "battle-status.shifted"

let every_frame_expected _ =
  assert_that (List.length frames)
    (equal_to ~printer:string_of_int (List.length expected))

let every_frame_shifted _ =
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (9 * List.length expected))

let case (path, probes) =
  path >:: fun _ ->
  assert_that
    (Some (Battle_status.poisoned (measurements probes)))
    (equal_to
       ~printer:(Option.fold ~none:"no label" ~some:string_of_bool)
       (List.assoc_opt (frame_name path) expected))

let shares poisoned =
  List.filter_map
    (fun (path, probes) ->
      match List.assoc_opt (frame_name path) expected with
      | Some p when p = poisoned -> Battle_status.share (measurements probes)
      | _ -> None)
    (frames @ shifted)

let fold f init xs = List.fold_left f init xs
let least = fold Float.min Float.infinity
let most = fold Float.max Float.neg_infinity

(* Poisoned: the least magenta share; clean: the most (limit 0.12). *)
let headroom _ =
  let on = shares true and off = shares false in
  Printf.printf
    "battle status: poisoned share >= %.3f; clean share <= %.3f (limit 0.12)\n"
    (least on) (most off);
  assert_that
    (List.length on, List.length off)
    (equal_to
       ~printer:(fun (a, b) -> Printf.sprintf "%d poisoned, %d clean" a b)
       (160, 110))

let () =
  run_test_tt_main
    ("SV battle status"
    >::: [
           "every frame has an expectation" >:: every_frame_expected;
           "every frame shifted 9 ways" >:: every_frame_shifted;
           "headroom" >:: headroom;
         ]
         @ List.map case frames @ List.map case shifted)

(* Battle_status on console A's frames (Scarlet in Traditional Chinese, the
   action menu of Atticus's battle in 05.21, 2026-12-09, images/battle-status,
   each redacted to the probed boxes): Skeledirge poisoned at full, orange and
   low HP (640-wide run frames) and at full HP (a 1080p capture), and no status on Skeledirge, Fletchinder and
   in the Starmobile's phase (run frames and two 1080p captures). Each frame
   with its colours shifted as another capture card might show it
   (fixtures/battle-status.shifted.probes.jsonl, regen_fixture.sh), named
   <shift>/<frame>, reads as the frame itself. The badge's headroom against
   the reader's limits is printed. *)

open OUnit2
open Matchers
open Sv_readers

let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)

let expected =
  [
    ("scarlet-atticus-poisoned-full-hp", true);
    ("scarlet-atticus-poisoned-low-hp", true);
    ("scarlet-varoom-poisoned-orange-hp", true);
    ("scarlet-atticus-poisoned-1080", true);
    ("scarlet-fletchinder-clean", false);
    ("scarlet-atticus-clean", false);
    ("scarlet-atticus-clean-orange-hp", false);
    ("scarlet-starmobile-clean", false);
    ("scarlet-atticus-clean-1080", false);
    ("scarlet-atticus-clean-1080-b", false);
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

let badge probes =
  Option.map
    (fun (s : Switch.Box_color.stats) -> s.mean)
    (Switch.Box_color.read (measurements probes) "sv.battle_status_badge")

let means poisoned =
  List.filter_map
    (fun (path, probes) ->
      match List.assoc_opt (frame_name path) expected with
      | Some p when p = poisoned -> badge probes
      | _ -> None)
    (frames @ shifted)

let fold f init xs = List.fold_left f init xs
let max_by f = fold (fun a c -> Float.max a (f c)) Float.neg_infinity
let min_by f = fold (fun a c -> Float.min a (f c)) Float.infinity

(* Poisoned: the least score and blue over green (limits 35 and 55); clean:
   the most of each. *)
let headroom _ =
  let on = means true and off = means false in
  let score = Battle_status.magenta_score
  and blue = Battle_status.blue_over_green in
  Printf.printf
    "battle status: poisoned score >= %.1f, blue over green >= %.1f; clean \
     score <= %.1f, blue over green <= %.1f (limits 35, 55)\n"
    (min_by score on) (min_by blue on) (max_by score off) (max_by blue off);
  assert_that
    (List.length on, List.length off)
    (equal_to
       ~printer:(fun (a, b) -> Printf.sprintf "%d poisoned, %d clean" a b)
       (40, 60))

let () =
  run_test_tt_main
    ("SV battle status"
    >::: [
           "every frame has an expectation" >:: every_frame_expected;
           "every frame shifted 9 ways" >:: every_frame_shifted;
           "headroom" >:: headroom;
         ]
         @ List.map case frames @ List.map case shifted)

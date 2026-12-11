(* Battle_blackout on console A's run frames (2026-12-06 to 12-10,
   readers/test/images/battle-blackout, each redacted to the probed boxes): the
   loss's line on black, printing and finished, in English and Traditional
   Chinese (02.28 Segin and 05.13 Iono, two losses that passed before the
   reader, and Ryme, Kofu and Atticus, which it failed); and what is no loss:
   the battle, its fade to black, black with and without the Center's compass,
   the nurse at the Center after the loss, and a won battle's banner and talk.
   Each frame with its colours shifted as another capture card might show it
   (readers/test/fixtures/battle-blackout.shifted.probes.jsonl,
   regen_fixture.sh), named <shift>/<frame>, reads as the frame itself. The
   black boxes' headroom against the reader's limits is printed. *)

open OUnit2
open Matchers
open Sv_actions

let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }
let shown probes = Battle_blackout.shown (measurements probes)

let fixture name =
  Image_probe_fixtures.read_image_probes
    ("../../readers/test/fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)

let expected =
  [
    ("loss-segin-arrow", true);
    ("loss-iono-arrow", true);
    ("loss-ryme-printing", true);
    ("loss-kofu-zh", true);
    ("loss-atticus-zh-arrow", true);
    ("battle-segin", false);
    ("fade-segin", false);
    ("black-segin", false);
    ("black-compass-segin", false);
    ("nurse-segin", false);
    ("win-banner-kofu", false);
    ("win-talk-kofu-zh", false);
  ]

let frames = fixture "battle-blackout"
let shifted = fixture "battle-blackout.shifted"
let shifts = 9

let every_frame_expected _ =
  assert_that (List.length frames)
    (equal_to ~printer:string_of_int (List.length expected))

let every_frame_shifted _ =
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (shifts * List.length expected))

let case (path, probes) =
  path >:: fun _ ->
  assert_that
    (List.assoc_opt (frame_name path) expected)
    (is_some_and (equal_to ~printer:string_of_bool (shown probes)))

(* The black boxes of every loss frame, shifted too. *)
let loss_boxes () =
  List.concat_map
    (fun (path, probes) ->
      if List.assoc_opt (frame_name path) expected = Some true then
        List.filter_map
          (fun (id, _) ->
            if String.starts_with ~prefix:"sv.battle_" id then
              Switch.Solid_color.stats (measurements probes) id
            else None)
          probes
      else [])
    (frames @ shifted)

(* Loss frames' black boxes: the most their means and stddevs sum to (limits
   100 and 10). *)
let headroom _ =
  let boxes = loss_boxes () in
  let max_by f =
    List.fold_left
      (fun a (s : Switch.Solid_color.stats) -> Float.max a (f s))
      0.
  in
  Printf.printf
    "blackout: loss boxes' means sum <= %.1f (limit 100), stddevs <= %.1f \
     (limit 10)\n"
    (max_by (fun s -> Switch.Solid_color.sum s.mean) boxes)
    (max_by (fun s -> Switch.Solid_color.sum s.stddev) boxes);
  assert_that (List.length boxes)
    (equal_to ~printer:string_of_int (5 * (1 + shifts) * 10))

let () =
  run_test_tt_main
    ("SV battle blackout"
    >::: [
           "every frame has an expectation" >:: every_frame_expected;
           "every frame shifted 9 ways" >:: every_frame_shifted;
           "headroom" >:: headroom;
         ]
         @ List.map case frames @ List.map case shifted)

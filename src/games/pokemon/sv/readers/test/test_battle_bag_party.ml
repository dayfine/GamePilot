(* Battle_bag.party_cursor on console A's 640-wide run frames (Scarlet and
   Violet, 2026-12-09 and 12-10, images/battle-bag-party, each redacted to the
   probed boxes): the Bag's party column with its cursor on row 0 as a heal
   asks which Pokémon it goes on, and frames where no cursor reads: the Bag's
   list, its Use box, the prompt fading in before the cursor shows, and
   frames with no Bag (the field, the action menu, a yellow screen, a frame
   lit on two rows). Each frame with its colours shifted as another capture
   card might show it (fixtures/battle-bag-party.shifted.probes.jsonl,
   regen_fixture.sh), named <shift>/<frame>, reads as the frame itself. No
   frame shows the cursor on another row: every heal so far went on the lead.
   The arrow shares' headroom against the reader's limit is printed. *)

open OUnit2
open Matchers
open Sv_readers

let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)

let expected : (string * int option) list =
  [
    ("violet-auction-cursor-0", Some 0);
    ("violet-kofu-cursor-0", Some 0);
    ("scarlet-kofu-cursor-0", Some 0);
    ("scarlet-kofu-cursor-0-b", Some 0);
    ("violet-larry-cursor-0", Some 0);
    ("violet-larry-cursor-0-b", Some 0);
    ("violet-ryme-cursor-0", Some 0);
    ("violet-ryme-cursor-0-b", Some 0);
    ("violet-atticus-cursor-0", Some 0);
    ("violet-ryme-use-box-none", None);
    ("violet-ryme-use-box-none-b", None);
    ("violet-ryme-list-none", None);
    ("violet-ryme-list-none-b", None);
    ("violet-ryme-list-none-c", None);
    ("violet-ryme-list-none-d", None);
    ("violet-ryme-which-pokemon-fading-none", None);
    ("violet-larry-field-none", None);
    ("violet-larry-field-none-b", None);
    ("violet-ryme-yellow-none", None);
    ("violet-ryme-field-none", None);
    ("violet-ryme-action-menu-none", None);
    ("violet-atticus-two-rows-none", None);
  ]

let show = function None -> "none" | Some i -> Printf.sprintf "row %d" i
let frames = fixture "battle-bag-party"
let shifted = fixture "battle-bag-party.shifted"

let case (path, probes) =
  path >:: fun _ ->
  match List.assoc_opt (frame_name path) expected with
  | None -> assert_failure (path ^ ": no expectation")
  | Some want ->
      assert_that
        (Battle_bag.party_cursor (measurements probes))
        (equal_to ~printer:show want)

let every_frame_expected _ =
  assert_that (List.length frames)
    (equal_to ~printer:string_of_int (List.length expected))

let every_frame_shifted _ =
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (9 * List.length expected))

(* The lowest share on a cursor's row and the highest elsewhere, over every
   frame read with the Bag shown. *)
let headroom _ =
  let lo = ref 1. and hi = ref 0. in
  List.iter
    (fun (path, probes) ->
      let m = measurements probes in
      match List.assoc_opt (frame_name path) expected with
      | Some (Some row) ->
          List.iter
            (fun i ->
              let s = Battle_bag.party_share m i in
              if i = row then lo := Float.min !lo s else hi := Float.max !hi s)
            (List.init Battle_bag.party_rows Fun.id)
      | Some None | None -> ())
    (frames @ shifted);
  Printf.printf
    "battle bag party cursor: cursor row at least %.2f, other rows at most \
     %.2f (limit %.2f)\n"
    !lo !hi Battle_bag.lit

let () =
  run_test_tt_main
    ("Sv_readers.Battle_bag.party_cursor"
    >::: [
           "every frame has an expectation" >:: every_frame_expected;
           "every frame shifted 9 ways" >:: every_frame_shifted;
           "headroom" >:: headroom;
         ]
         @ List.map case frames @ List.map case shifted)

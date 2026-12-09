(* Main_menu's party column, with Menu_highlight and Menu_rows over it, on
   Violet's main menu (images/main-menu, regen_fixture.sh): the cursor on the
   party column's third card (the 1080p failure frame of 05.19 testing-10,
   whose X waits timed out, and a 640-wide frame of 05.18 testing-5), on the
   lead's card, on the list's Bag, and the overworld with no menu (a night
   field, a yellow sign and a yellow stripe where the cards would be). Each
   frame with its colours shifted as another capture card might show it
   (fixtures/main-menu.shifted.probes.jsonl) reads the same.

   Headroom, shifts included (printed below): the lit card's name strip has
   blue 0 to 16 (limit 80) and spreads summing to 10.7 at most (limit 16, or
   blue 30 at most), its corner spreads summing to 11.7 at most (limit 30); on
   the overworld frames no card has both strips yellow (the sign and the
   stripe light one each). *)

open OUnit2
open Matchers
open Sv_readers

let fixture path = Image_probe_fixtures.read_image_probes path
let frame_name path = Filename.remove_extension (Filename.basename path)
let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

type menu = Menu_rows.t = Party of int | Row of int [@@deriving show]

type read = {
  party : int option;
  shown : bool;
  on_lead : bool;
  place : menu option;
}
[@@deriving show]

let none = { party = None; shown = false; on_lead = false; place = None }

let on_party k =
  { party = Some k; shown = true; on_lead = k = 0; place = Some (Party k) }

let expected =
  [
    ("left-lead-academy", on_party 0);
    ("left-slot3-night", on_party 2);
    ("left-slot3-orthworm-pit", on_party 2);
    ("right-bag-night", { none with shown = true; place = Some (Row 0) });
    ("none-overworld-night", none);
    ("none-yellow-sign", none);
    ("none-yellow-stripe", none);
  ]

let frames = fixture "fixtures/main-menu.probes.jsonl"
let shifted = fixture "fixtures/main-menu.shifted.probes.jsonl"
let shifts = 9

let read probes =
  let m = measurements probes in
  {
    party = Main_menu.party_cursor m;
    shown = Menu_highlight.shown m;
    on_lead = Menu_highlight.on_lead_card m;
    place = Menu_rows.read m;
  }

let case (path, probes) =
  path >:: fun _ ->
  assert_that (read probes)
    (equal_to ~printer:show_read (List.assoc (frame_name path) expected))

let stats probes id = Switch.Solid_color.stats (measurements probes) id

let headroom (path, probes) =
  match List.assoc (frame_name path) expected with
  | { party = Some k; _ } -> (
      let name = stats probes (Printf.sprintf "sv.main_menu_party%d_name" k) in
      let corner =
        stats probes (Printf.sprintf "sv.main_menu_party%d_corner" k)
      in
      match (name, corner) with
      | Some n, Some c ->
          Printf.printf "%s: name blue %.1f spread %.1f, corner spread %.1f\n"
            path n.mean.b
            (Switch.Solid_color.sum n.stddev)
            (Switch.Solid_color.sum c.stddev)
      | _ -> ())
  | _ -> ()

let every_frame_expected _ =
  assert_that (List.length frames)
    (equal_to ~printer:string_of_int (List.length expected))

let every_frame_shifted _ =
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (shifts * List.length expected))

let missing_probe _ = assert_that (read []) (equal_to ~printer:show_read none)

let () =
  List.iter headroom (frames @ shifted);
  run_test_tt_main
    ("SV main menu's party column"
    >::: [
           "every frame has an expectation" >:: every_frame_expected;
           "every frame shifted 9 ways" >:: every_frame_shifted;
           "no probe, no menu" >:: missing_probe;
         ]
         @ List.map case frames @ List.map case shifted)

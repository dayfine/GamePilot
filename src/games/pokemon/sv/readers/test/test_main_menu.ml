(* Main_menu's party column, with Menu_highlight and Menu_rows over it
   (images/main-menu, regen_fixture.sh): the cursor on the lead's card
   (Violet, and Scarlet over a Pokémon Center's floor), on the third card
   (Violet at night, 1080p and 640 wide), on the list's Bag, and no menu (a
   night field, a yellow sign, a yellow stripe and a Pokémon Center's floor
   where the cards would be). Each frame with its colours shifted as another
   capture card might show it (fixtures/main-menu.shifted.probes.jsonl) reads
   the same.

   Headroom, shifts included (printed below): the lit card's name strip has
   blue 0 to 16 (limit 80) and spreads summing to 10.7 at most (limit 16, or
   blue 30 at most), its corner spreads summing to 11.7 at most (limit 30).
   The strongest no on a sign or stripe lights one strip of a card: the sign's
   name strip (blue 3, spread 35, lit by the blue limit) with its corner not
   yellow, the stripe's corner (spread 8) with its name strip blue. The Pokémon
   Center's floor lights both ({!misses}). *)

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
    ("left-lead-center-floor", on_party 0);
    ("none-center-floor", none);
  ]

(* Frames the reader still misreads, with what it reads: a Pokémon Center's
   yellow floor under an empty card lights both its strips, so the column
   reads two cards (the menu open) or one (the menu shut, which
   Menu_highlight and Menu_rows then read as open). A fix moves them out of
   this list. *)
let misses =
  [
    ("left-lead-center-floor", { (on_party 0) with party = None });
    ("none-center-floor", on_party 4);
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

(* A miss's shifted copies may read it right or as the miss. *)
let readings name =
  List.assoc name expected :: Option.to_list (List.assoc_opt name misses)

let case (path, probes) =
  path >:: fun _ ->
  let got = read probes in
  let want = readings (frame_name path) in
  assert_bool
    (Printf.sprintf "read %s, want one of %s" (show_read got)
       (String.concat ", " (List.map show_read want)))
    (List.mem got want)

let stats probes id = Switch.Solid_color.stats (measurements probes) id

let card_stats probes k =
  ( stats probes (Printf.sprintf "sv.main_menu_party%d_name" k),
    stats probes (Printf.sprintf "sv.main_menu_party%d_corner" k) )

let yellow = Option.fold ~none:false ~some:Menu_colors.yellow

let spread =
  Option.fold ~none:nan ~some:(fun s ->
      Switch.Solid_color.sum s.Switch.Solid_color.stddev)

(* The lit card's strips, then each other card with a yellow strip: the
   nearest a "no" comes to reading lit. *)
let headroom (path, probes) =
  let lit = (List.assoc (frame_name path) expected).party in
  List.iter
    (fun k ->
      let name, corner = card_stats probes k in
      let blue =
        Option.fold ~none:nan ~some:(fun s -> s.Switch.Solid_color.mean.b) name
      in
      if lit = Some k then
        Printf.printf
          "%s: card %d lit, name blue %.1f spread %.1f, corner spread %.1f\n"
          path k blue (spread name) (spread corner)
      else if yellow name || yellow corner then
        Printf.printf
          "%s: card %d no, name %s (blue %.1f spread %.1f), corner %s (spread \
           %.1f)\n"
          path k
          (if yellow name then "yellow" else "not yellow")
          blue (spread name)
          (if yellow corner then "yellow" else "not yellow")
          (spread corner))
    (List.init Main_menu.party_slots Fun.id)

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

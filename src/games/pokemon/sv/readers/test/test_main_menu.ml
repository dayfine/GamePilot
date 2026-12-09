(* Main_menu's party column, with Menu_highlight and Menu_rows over it
   (images/main-menu, regen_fixture.sh): the cursor
   on the lead's card (Violet, and Scarlet over a Pokémon Center's floor), on
   the third card (Violet at night, 1080p and 640 wide), on the list's Bag,
   and no menu: a night field, a yellow sign, a yellow stripe, a Pokémon
   Center's floor, sand, a gym's banner, and the yellow rows of Options and
   of a summary's Remember Moves where a card would be. Each frame with its
   colours shifted as another capture card might show it
   (fixtures/main-menu.shifted.probes.jsonl) reads the same. The headroom
   between the weakest lit card and the strongest false one is printed. *)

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
    ("none-options-row", none);
    ("none-sand-lead", none);
    ("none-remember-moves", none);
    ("none-gym-banner", none);
  ]

(* Frames Menu_highlight and Menu_rows still misread, with what they read:
   sand under the lead's card is yellow enough for Menu_highlight's lead strip,
   which stays as lenient as before so older wire logs replay the same, so the
   menu reads open on the lead (or, on some shifts, open with no place). A fix
   moves them out of this list. *)
let lead_on_sand = { none with shown = true; on_lead = true }

let misses =
  [
    ( "none-sand-lead",
      [ { lead_on_sand with place = Some (Party 0) }; lead_on_sand ] );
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

(* A miss and its shifted copies may read it right or as the miss. *)
let readings name =
  List.assoc name expected
  :: Option.value ~default:[] (List.assoc_opt name misses)

let case (path, probes) =
  path >:: fun _ ->
  let got = read probes in
  let want = readings (frame_name path) in
  assert_bool
    (Printf.sprintf "read %s, want one of %s" (show_read got)
       (String.concat ", " (List.map show_read want)))
    (List.mem got want)

let stats probes id = Switch.Solid_color.stats (measurements probes) id

let party_stats probes k part =
  stats probes (Printf.sprintf "sv.main_menu_party%d_%s" k part)

let parts = [ "name"; "corner"; "letters"; "bar" ]

let show_stats =
  Option.fold ~none:"none" ~some:(fun (s : Switch.Solid_color.stats) ->
      Printf.sprintf "(%.0f, %.0f, %.0f) spread %.1f" s.mean.r s.mean.g s.mean.b
        (Switch.Solid_color.sum s.stddev))

let yellow = Option.fold ~none:false ~some:Menu_colors.yellow

(* The lit card's four boxes, then each other card with a yellow strip: the
   nearest a "no" comes to reading lit. *)
let headroom (path, probes) =
  let lit = (List.assoc (frame_name path) expected).party in
  List.iter
    (fun k ->
      let each = List.map (party_stats probes k) parts in
      if
        lit = Some k
        || List.exists yellow (List.filteri (fun i _ -> i < 2) each)
      then
        Printf.printf "%s: card %d %s: %s\n" path k
          (if lit = Some k then "lit" else "no")
          (String.concat "; "
             (List.map2 (fun p s -> p ^ " " ^ show_stats s) parts each)))
    (List.init Main_menu.party_slots Fun.id)

let card_alone probes k =
  let prefix = Printf.sprintf "sv.main_menu_party%d_" k in
  List.filter (fun (id, _) -> String.starts_with ~prefix id) probes

let lit_cards () =
  List.filter_map
    (fun (path, probes) ->
      Option.map
        (fun k -> List.map (party_stats probes k) parts)
        (List.assoc (frame_name path) expected).party)
    (frames @ shifted)

(* Cards on "no" frames with both strips yellow: the third and fourth boxes
   alone keep them unlit. *)
let false_cards () =
  List.concat_map
    (fun (path, probes) ->
      List.filter
        (fun k ->
          (List.assoc (frame_name path) expected).party <> Some k
          && yellow (party_stats probes k "name")
          && yellow (party_stats probes k "corner"))
        (List.init Main_menu.party_slots Fun.id)
      |> List.map (fun k -> card_alone probes k))
    (frames @ shifted)

let summary () =
  let pick f = List.filter_map (fun each -> Option.map f each) in
  let letters = pick Fun.id (List.map (fun e -> List.nth e 2) (lit_cards ())) in
  let bars = pick Fun.id (List.map (fun e -> List.nth e 3) (lit_cards ())) in
  let spread (s : Switch.Solid_color.stats) = Switch.Solid_color.sum s.stddev in
  let fold f init l = List.fold_left f init l in
  let falses = false_cards () in
  Printf.printf
    "headroom: %d lit cards: letters spread %.1f at least (limit 60), blue \
     %.1f at most (limit 100); bar spread %.1f at most (limit 50). %d false \
     cards with both strips yellow, %d read lit alone\n"
    (List.length letters)
    (fold (fun a s -> Float.min a (spread s)) infinity letters)
    (fold
       (fun a (s : Switch.Solid_color.stats) -> Float.max a s.mean.b)
       0. letters)
    (fold (fun a s -> Float.max a (spread s)) 0. bars)
    (List.length falses)
    (List.length
       (List.filter
          (fun probes -> Main_menu.party_cursor (measurements probes) <> None)
          falses))

let every_frame_expected _ =
  assert_that (List.length frames)
    (equal_to ~printer:string_of_int (List.length expected))

let every_frame_shifted _ =
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (shifts * List.length expected))

let missing_probe _ = assert_that (read []) (equal_to ~printer:show_read none)

let () =
  List.iter headroom (frames @ shifted);
  summary ();
  run_test_tt_main
    ("SV main menu's party column"
    >::: [
           "every frame has an expectation" >:: every_frame_expected;
           "every frame shifted 9 ways" >:: every_frame_shifted;
           "no probe, no menu" >:: missing_probe;
         ]
         @ List.map case frames @ List.map case shifted)

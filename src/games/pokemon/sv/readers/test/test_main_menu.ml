(* Main_menu's party column, with Menu_highlight and Menu_rows over it, on
   every Main Menu scene frame (scenes/main_menu, probed into
   fixtures/scenes.probes.jsonl) and its 9 colour shifts
   (fixtures/main_menu.shifted.probes.jsonl), plus the redacted frames
   (images/main-menu, regen_fixture.sh): the cursor on the lead's card
   (Violet; Scarlet over a Pokémon Center's floor and over sand; Scarlet in
   Traditional Chinese with an orange HP bar and with the lead's icon over its
   name strip), on the third card (Violet at night, 1080p and 640 wide), on
   the list's Bag, and no menu: a night field, a yellow sign, a yellow stripe,
   a Pokémon Center's floor, sand and orange rocks under the lead's card, a
   sunset sky, a Team Star banner, the Mart's highlighted row, a gym's banner,
   and the yellow rows of Options and of a summary's Remember Moves where a
   card would be. Each frame with its colours shifted as another capture card
   might show it (fixtures/main-menu.shifted.probes.jsonl) reads the same. The
   headroom between the weakest lit card and the strongest false one is
   printed, and how the lead's strip lit alone is turned down. *)

open OUnit2
open Matchers
open Sv_readers
module Scenes = Reader_test_scenes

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
    ("left-lead-center-floor", on_party 0);
    ("left-lead-icon-gate", on_party 0);
    ("left-lead-orange-hp", on_party 0);
    ("left-lead-sand", on_party 0);
    ("left-slot3-night", on_party 2);
    ("left-slot3-orthworm-pit", on_party 2);
    ("right-bag-night", { none with shown = true; place = Some (Row 0) });
    ("none-overworld-night", none);
    ("none-yellow-sign", none);
    ("none-yellow-stripe", none);
    ("none-center-floor", none);
    ("none-options-row", none);
    ("none-sand-lead", none);
    ("none-orange-rocks", none);
    ("none-sunset-sky", none);
    ("none-star-barrage", none);
    ("none-mart-list", none);
    ("none-remember-moves", none);
    ("none-gym-banner", none);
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

(* What a wire log recorded before the lead's card's other boxes were probed
   holds: the strips alone. *)
let without_lead_card probes =
  List.filter
    (fun (id, _) -> not (String.starts_with ~prefix:"sv.main_menu_party0_" id))
    probes

let strip_alone_lit probes =
  Menu_highlight.on_lead_card (measurements (without_lead_card probes))

(* "No" frames whose lead strip lights alone, and which of the card's other
   boxes keep each unlit. *)
let lead_summary () =
  let alone =
    List.filter
      (fun (path, probes) ->
        (List.assoc (frame_name path) expected).party <> Some 0
        && strip_alone_lit probes)
      (frames @ shifted)
  in
  let box_fails (_, probes) part check =
    not
      (Switch.Solid_color.holds (measurements probes)
         ("sv.main_menu_party0_" ^ part)
         check)
  in
  let spread (s : Switch.Solid_color.stats) = Switch.Solid_color.sum s.stddev in
  let corner_fails f =
    box_fails f "corner" (fun s -> Menu_colors.yellow s && spread s <= 30.)
  in
  let letters_fail f =
    box_fails f "letters" (fun s -> spread s >= 60. && s.mean.b <= 100.)
  in
  let count p = List.length (List.filter p alone) in
  Printf.printf
    "lead strip: %d no frames light it alone, %d of them with the card lit; \
     unlit by the corner on %d, by the letters on %d, by the bar alone on %d\n"
    (List.length alone)
    (count (fun (_, probes) ->
         Main_menu.party_card (measurements probes) 0 = Some true))
    (count corner_fails) (count letters_fail)
    (count (fun f -> not (corner_fails f || letters_fail f)))

let sand_without_card _ =
  let _, sand =
    List.find (fun (path, _) -> frame_name path = "none-sand-lead") frames
  in
  assert_bool "an older wire log reads sand as the lead's strip"
    (strip_alone_lit sand)

let every_frame_expected _ =
  assert_that (List.length frames)
    (equal_to ~printer:string_of_int (List.length expected))

let every_frame_shifted _ =
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (shifts * List.length expected))

(* Every lit card's HP bar shows HP (green, or orange on the low-HP lead):
   never a fainted one's track. *)
let lit_card_not_fainted _ =
  List.iter
    (fun (path, probes) ->
      match (List.assoc (frame_name path) expected).party with
      | Some k ->
          assert_that
            (Main_menu.party_fainted (measurements probes) k)
            (equal_to ~msg:path ~printer:[%show: bool option] (Some false))
      | None -> ())
    (frames @ shifted)

(* No frame of a fainted card on the main menu yet: the track's colour as
   Battle_party_health reads it on a lit card (83, 86, 51), and the main
   menu's (80, 86, 50). *)
let bar colour : Effects.measurements =
  {
    seq = 1;
    t_ms = 0.;
    probes =
      [
        ( "sv.main_menu_party0_bar",
          Wire.Color_stats
            { mean = colour; stddev = { r = 3.; g = 3.; b = 3. } } );
      ];
  }

let fainted_track _ =
  let read c = Main_menu.party_fainted (bar c) 0 in
  assert_that
    [
      read { r = 83.; g = 86.; b = 51. };
      read { r = 80.; g = 86.; b = 50. };
      read { r = 34.; g = 222.; b = 31. };
      read { r = 253.; g = 154.; b = 1. };
      read { r = 240.; g = 60.; b = 40. };
      Main_menu.party_fainted (measurements []) 0;
    ]
    (equal_to ~printer:[%show: bool option list]
       [ Some true; Some true; Some false; Some false; Some false; None ])

let missing_probe _ = assert_that (read []) (equal_to ~printer:show_read none)

type scene_read = { cursor : int option; menu : read } [@@deriving show]

let read_scene probes =
  let m = measurements probes in
  { cursor = Main_menu.cursor m; menu = read probes }

let on_row ?(cursor = None) r =
  { cursor; menu = { none with shown = true; place = Some (Row r) } }

let on_lead_scene = { cursor = None; menu = on_party 0 }

let main_menu_expected =
  [
    ("auto-heal-card-page-2", on_row 0);
    ("auto-heal-card-page-3", on_row 0);
    ("main-menu-dark-background", on_row ~cursor:(Some 0) 0);
    ("main-menu-on-options", on_row ~cursor:(Some 0) 0);
    ("main-menu-on-save", on_row ~cursor:(Some 1) 1);
    ("main-menu", on_lead_scene);
    ("menu-bag-over-sky", on_row 0);
    ("menu-party-card", on_lead_scene);
    ("save-prompt-on-yes", on_row ~cursor:(Some 1) 1);
    ("save-yes-no", on_lead_scene);
    ("saved-message", on_row ~cursor:(Some 1) 1);
    ("saving", on_row ~cursor:(Some 1) 1);
  ]

let load_scenes () =
  match Scenes.load_scenes "fixtures/scenes.probes.jsonl" with
  | Ok frames -> frames
  | Error msg -> assert_failure msg

let main_menu_theme _ =
  let frames = load_scenes () in
  let check (frame : Scenes.scene_frame) want =
    let got = read_scene frame.probes in
    if got = want then Ok ()
    else
      Error
        (Printf.sprintf "expected %s, got %s" (show_scene_read want)
           (show_scene_read got))
  in
  match
    Scenes.check_theme ~theme:"main_menu" ~frames ~expected:main_menu_expected
      ~check
  with
  | Ok () -> ()
  | Error errs ->
      assert_failure
        (String.concat "\n" (List.map Scenes.format_theme_error errs))

let main_menu_shifted = fixture "fixtures/main_menu.shifted.probes.jsonl"

let every_main_menu_shifted _ =
  assert_that
    (List.length main_menu_shifted)
    (equal_to ~printer:string_of_int (shifts * List.length main_menu_expected))

let main_menu_shifted_case (path, probes) =
  path >:: fun _ ->
  let name = frame_name path in
  match List.assoc_opt name main_menu_expected with
  | None -> assert_failure ("no expectation for " ^ name)
  | Some want ->
      assert_that (read_scene probes) (equal_to ~printer:show_scene_read want)

let () =
  List.iter headroom (frames @ shifted);
  summary ();
  lead_summary ();
  run_test_tt_main
    ("SV main menu's party column"
    >::: [
           "main_menu theme expectations" >:: main_menu_theme;
           "every main_menu scene frame shifted 9 ways"
           >:: every_main_menu_shifted;
           "every frame has an expectation" >:: every_frame_expected;
           "every frame shifted 9 ways" >:: every_frame_shifted;
           "no probe, no menu" >:: missing_probe;
           "a lit card shows HP, not the fainted track" >:: lit_card_not_fainted;
           "the fainted track, not a fill" >:: fainted_track;
           "an older wire log reads the strip alone" >:: sand_without_card;
         ]
         @ List.map main_menu_shifted_case main_menu_shifted
         @ List.map case frames @ List.map case shifted)

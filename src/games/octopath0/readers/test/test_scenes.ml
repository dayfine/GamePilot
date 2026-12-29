(* What every reader but the cards' says about each captured scene: a scene of
   one kind is also the others' negative, since the whole reading is compared. *)

open Octopath0_readers
module Scenes = Reader_test_scenes

let words parts = String.concat ", " (List.filter (fun s -> s <> "") parts)
let shown name = function true -> name | false -> ""
let opt text = Option.fold ~none:"" ~some:text

let panel_text (p : Battle_panel.t) =
  Printf.sprintf "panel%s%s"
    (opt (fun r -> Printf.sprintf " acting %d" (r + 1)) p.acting_row)
    (String.concat ""
       (List.map (fun p -> " down " ^ Party_member.place_text p) p.fallen))

let boost_text = function
  | Battle_words.Unboosted -> "unboosted"
  | Partly -> "partly boosted"
  | Full -> "boost full"

let message_text = function
  | Battle_words.Money_received -> "money received"
  | Escape_failed -> "escape failed"
  | Escaped -> "escaped"

let battle_text (b : Battle_screen.t) =
  words
    [
      opt panel_text b.panel;
      opt Party_member.name b.words.actor;
      opt Battle_cursor.text b.cursor;
      opt boost_text b.words.boost;
      opt (fun p -> "ally " ^ Party_member.place_text p) b.ally;
      opt message_text b.words.message;
    ]

let page_text = function
  | Ship_menu.Main -> "main menu"
  | Recovery -> "recovery"
  | Formation -> "formation"
  | Items -> "items"

let menu_text (m : Ship_menu.t) =
  words
    ([
       opt page_text m.page;
       opt (Printf.sprintf "row %d") m.main_row;
       opt Party_member.name m.healer;
       shown "first skill" m.on_first_skill;
     ]
    @ List.map (fun p -> "hand " ^ Party_member.place_text p) m.card_hands
    @ [
        shown "healing tab" m.healing_tab;
        opt (Printf.sprintf "item row %d") m.item_row;
      ]
    @ List.map
        (fun (i, row) -> Printf.sprintf "%s at %d" (Healing_item.name i) row)
        m.item_rows)

let field_text (f : Field_place.t) =
  words
    [
      shown "at sea" f.at_sea;
      shown "can land" f.can_land;
      shown "boat" f.boat;
      shown "octopus lookout" f.octopus_lookout;
    ]

let reading (frame : Scenes.scene_frame) =
  let m : Effects.measurements =
    { seq = 0; t_ms = 0.; probes = frame.probes }
  in
  words
    [
      battle_text (Battle_screen.read m);
      menu_text (Ship_menu.read m);
      field_text (Field_place.read m);
    ]

let expected =
  [
    ( "battle",
      [
        ("collector-boost-max", "panel acting 4, 芬恩, skill row 1, boost full");
        ("collector-skills", "panel acting 4, 芬恩, skill row 1, unboosted");
        ("decoy-commands", "panel acting 3, 歐爾貝克, command row 1, unboosted");
        ("escaped", "escaped");
        ("healer-boosted", "panel acting 1, 畢烏斯, skill row 0, partly boosted");
        ("healer-picks-ally", "panel acting 1, ally row 2 front");
        ("healer-picks-collector", "panel acting 1, ally row 4 front");
        ("money-received", "panel acting 4, money received");
        ( "netter-after-failed-escape",
          "panel acting 2, Kosmos, skill row 0, unboosted" );
        ("netter-skills", "panel acting 2, Kosmos, skill row 3, unboosted");
        ("no-escape", "escape failed");
        ( "reserve-commands",
          "panel acting 4 down row 4 back, command row 5, unboosted" );
        ( "thief-in-front",
          "panel acting 3 down row 4 back, 克爾薩斯, command row 6, unboosted" );
        ("turn-opens-in-skills", "panel acting 4, 芬恩, skill row 1, unboosted");
      ] );
    ( "field",
      [
        ("landing", "boat");
        ("octopus-again", "octopus lookout");
        ("octopus", "octopus lookout");
        ("sea-can-land", "at sea, can land");
        ("sea-can-land-near", "at sea, can land");
        ("sea", "at sea");
      ] );
    ( "menu",
      [
        ("formation-picked", "formation, hand row 4 front");
        ("formation-second", "formation, hand row 4 back");
        ("formation-swapped", "formation, hand row 4 back");
        ("formation", "formation, hand row 1 front");
        ("front-healed", "recovery, 畢烏斯, hand row 1 front");
        ("heal-targets", "recovery, 畢烏斯, hand row 1 front, hand row 3 front");
        ("healer-row", "recovery, 畢烏斯");
        ("items-first-tab", "items");
        ("items-tab", "items, healing tab, 恢復SP的李子 at 6, 復活的橄欖 at 11");
        ( "items-on-plum",
          "items, healing tab, item row 6, 恢復SP的李子 at 6, 復活的橄欖 at 11" );
        ( "items-on-large-plum",
          "items, healing tab, item row 7, 恢復SP的李子 at 6, 復活的橄欖 at 11" );
        ( "plum-target",
          "items, hand row 1 front, healing tab, 恢復SP的李子 at 6, 復活的橄欖 at 11" );
        ( "plum-used",
          "items, hand row 1 front, healing tab, 恢復SP的李子 at 6, 復活的橄欖 at 11" );
        ("main-four-hurt", "main menu, row 3");
        ("revive-row", "recovery, 席亞莎, first skill");
        ("revive-target", "recovery, 席亞莎, hand row 4 front");
        ("reviver-row", "recovery, 席亞莎");
        ("two-down", "recovery, 席亞莎, hand row 2 front");
      ] );
    ("other", [ ("battle-opens", ""); ("cave-path", ""); ("title", "") ]);
  ]

let check frames (theme, expected) =
  let check frame expectation =
    let got = reading frame in
    if got = expectation then Ok () else Error ("read: " ^ got)
  in
  Table_test.report theme
    (Result.map_error
       (fun errors ->
         String.concat "\n" (List.map Scenes.format_theme_error errors))
       (Scenes.check_theme ~theme ~frames ~expected ~check))

let () =
  (match Scenes.load_scenes "fixtures/scenes.probes.jsonl" with
  | Error e -> Table_test.report "fixture" (Error e)
  | Ok frames -> List.iter (check frames) expected);
  Table_test.finish ()

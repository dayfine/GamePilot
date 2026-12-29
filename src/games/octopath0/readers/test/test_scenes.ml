(* What every reader but the cards' says about each captured scene: a scene of
   one kind is also the others' negative, since the whole reading is compared. *)

open OUnit2
open Matchers
open Octopath0_readers
module Scenes = Reader_test_scenes

(* The text of a reading, for a failure's message. *)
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

type reading = {
  battle : Battle_screen.t;
  menu : Ship_menu.t;
  field : Field_place.t;
}

let text r =
  words [ battle_text r.battle; menu_text r.menu; field_text r.field ]

let reading (frame : Scenes.scene_frame) =
  let m : Effects.measurements =
    { seq = 0; t_ms = 0.; probes = frame.probes }
  in
  {
    battle = Battle_screen.read m;
    menu = Ship_menu.read m;
    field = Field_place.read m;
  }

(* What the scenes show, each from a reading of nothing. *)
let nothing =
  {
    battle =
      {
        cursor = None;
        panel = None;
        ally = None;
        words = { actor = None; boost = None; message = None };
      };
    menu =
      {
        page = None;
        main_row = None;
        healer = None;
        on_first_skill = false;
        card_hands = [];
        healing_tab = false;
        item_row = None;
        item_rows = [];
      };
    field =
      {
        at_sea = false;
        can_land = false;
        boat = false;
        octopus_lookout = false;
      };
  }

let front row : Party_member.place = { row; side = Front }
let back row : Party_member.place = { row; side = Back }

let battle ?acting ?(fallen = []) ?actor ?cursor ?boost ?ally ?message () =
  {
    nothing with
    battle =
      {
        cursor;
        ally;
        panel = Some { acting_row = acting; fallen };
        words = { actor; boost; message };
      };
  }

let message m =
  {
    nothing with
    battle =
      {
        nothing.battle with
        words = { actor = None; boost = None; message = Some m };
      };
  }

let menu page change =
  { nothing with menu = change { nothing.menu with page = Some page } }

let recovery ?(on_first_skill = false) ?(hands = []) healer =
  menu Recovery (fun m ->
      { m with healer = Some healer; on_first_skill; card_hands = hands })

let formation hand = menu Formation (fun m -> { m with card_hands = [ hand ] })

(* The bag's healing tab, with the farm's items on their rows. *)
let bag ?item_row ?(hands = []) () =
  menu Items (fun m ->
      {
        m with
        healing_tab = true;
        item_row;
        card_hands = hands;
        item_rows = [ (Sp_plum, 6); (Revive_olive, 11) ];
      })

let at_sea = { nothing.field with at_sea = true }

let battle_scenes =
  [
    ( "collector-boost-max",
      battle ~acting:3 ~actor:Collector ~cursor:(Skills 1) ~boost:Full () );
    ( "collector-skills",
      battle ~acting:3 ~actor:Collector ~cursor:(Skills 1) ~boost:Unboosted ()
    );
    ( "decoy-commands",
      battle ~acting:2 ~actor:Decoy ~cursor:(Commands 1) ~boost:Unboosted () );
    ("escaped", message Escaped);
    ( "healer-boosted",
      battle ~acting:0 ~actor:Healer ~cursor:(Skills 0) ~boost:Partly () );
    ("healer-picks-ally", battle ~acting:0 ~ally:(front 1) ());
    ("healer-picks-collector", battle ~acting:0 ~ally:(front 3) ());
    ("money-received", battle ~acting:3 ~message:Money_received ());
    ( "netter-after-failed-escape",
      battle ~acting:1 ~actor:Netter ~cursor:(Skills 0) ~boost:Unboosted () );
    ( "netter-skills",
      battle ~acting:1 ~actor:Netter ~cursor:(Skills 3) ~boost:Unboosted () );
    ("no-escape", message Escape_failed);
    ( "reserve-commands",
      battle ~acting:3
        ~fallen:[ back 3 ]
        ~cursor:(Commands 5) ~boost:Unboosted () );
    ( "thief-in-front",
      battle ~acting:2
        ~fallen:[ back 3 ]
        ~actor:Thief ~cursor:(Commands 6) ~boost:Unboosted () );
    ( "turn-opens-in-skills",
      battle ~acting:3 ~actor:Collector ~cursor:(Skills 1) ~boost:Unboosted ()
    );
  ]

let field_scenes =
  let at field = { nothing with field } in
  let lookout = at { nothing.field with octopus_lookout = true } in
  [
    ("landing", at { nothing.field with boat = true });
    ("octopus-again", lookout);
    ("octopus", lookout);
    ("sea-can-land", at { at_sea with can_land = true });
    ("sea-can-land-near", at { at_sea with can_land = true });
    ("sea", at at_sea);
  ]

let menu_scenes =
  [
    ("formation-picked", formation (front 3));
    ("formation-second", formation (back 3));
    ("formation-swapped", formation (back 3));
    ("formation", formation (front 0));
    ("front-healed", recovery Healer ~hands:[ front 0 ]);
    ("heal-targets", recovery Healer ~hands:[ front 0; front 2 ]);
    ("healer-row", recovery Healer);
    ("items-first-tab", menu Items Fun.id);
    ("items-tab", bag ());
    ("items-on-plum", bag ~item_row:6 ());
    ("items-on-large-plum", bag ~item_row:7 ());
    ("plum-target", bag ~hands:[ front 0 ] ());
    ("plum-used", bag ~hands:[ front 0 ] ());
    ("main-four-hurt", menu Main (fun m -> { m with main_row = Some 3 }));
    ("revive-row", recovery Reviver ~on_first_skill:true);
    ("revive-target", recovery Reviver ~hands:[ front 3 ]);
    ("reviver-row", recovery Reviver);
    ("two-down", recovery Reviver ~hands:[ front 1 ]);
  ]

let other_scenes =
  List.map
    (fun name -> (name, nothing))
    [ "battle-opens"; "cave-path"; "title" ]

let fixture = Scenes.load_scenes "fixtures/scenes.probes.jsonl"

(* Every scene of the theme reads as expected, and none lacks an expectation. *)
let reads theme expected =
  let check frame want =
    let got = reading frame in
    if got = want then Ok () else Error ("read: " ^ text got)
  in
  let errors frames =
    match Scenes.check_theme ~theme ~frames ~expected ~check with
    | Ok () -> []
    | Error errors -> errors
  in
  let printer es = String.concat "\n" (List.map Scenes.format_theme_error es) in
  theme >:: fun _ ->
  assert_that fixture (is_ok_and_holds (field errors (equal_to ~printer [])))

let () =
  run_test_tt_main
    ("scenes"
    >::: [
           reads "battle" battle_scenes;
           reads "field" field_scenes;
           reads "menu" menu_scenes;
           reads "other" other_scenes;
         ])

(* What every reader says about each captured scene, and about a copy of it with
   its colours shifted (dev/reader_fixtures/shift_frame.py --one): a scene of
   one kind is also the others' negative, since the whole reading is compared.
   The cards' numbers are in test_party_cards.ml. *)

open OUnit2
open Matchers
open Octopath0_readers

let party = Captured_party.party

module Scenes = Reader_test_scenes

(* The text of a reading, for a failure's message. *)
let words parts = String.concat ", " (List.filter (fun s -> s <> "") parts)
let shown name = function true -> name | false -> ""
let opt text = Option.fold ~none:"" ~some:text

let panel_text (p : Battle_panel.t) =
  Printf.sprintf "panel%s%s"
    (opt (fun r -> Printf.sprintf " acting %d" (r + 1)) p.acting_row)
    (String.concat ""
       (List.map (fun p -> " down " ^ Party_place.text p) p.fallen))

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
      opt (fun (c : Character.t) -> c.name) b.words.actor;
      opt Battle_cursor.text b.cursor;
      opt boost_text b.words.boost;
      opt (fun p -> "ally " ^ Party_place.text p) b.ally;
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
       opt (fun (c : Character.t) -> c.name) m.healer;
       shown "first skill" m.on_first_skill;
     ]
    @ List.map (fun p -> "hand " ^ Party_place.text p) m.card_hands
    @ [
        shown "healing tab" m.healing_tab;
        opt (Printf.sprintf "item row %d") m.item_row;
      ])

let items_text =
  List.map (fun (i, row) -> Printf.sprintf "%s at %d" (Healing_item.name i) row)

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
  items : (Healing_item.t * int) list;
  field : Field_place.t;
}

let text r =
  words
    ([ battle_text r.battle; menu_text r.menu ]
    @ items_text r.items
    @ [ field_text r.field ])

let reading (frame : Scenes.scene_frame) =
  let m : Effects.measurements =
    { seq = 0; t_ms = 0.; probes = frame.probes }
  in
  {
    battle = Battle_screen.read ~party m;
    menu = Ship_menu.read ~party m;
    items = Ship_menu.item_rows m;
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
      };
    items = [];
    field =
      {
        at_sea = false;
        can_land = false;
        boat = false;
        octopus_lookout = false;
      };
  }

let front row : Party_place.t = { row; side = Front }
let back row : Party_place.t = { row; side = Back }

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

(* The bag's healing tab, with the items this reader knows on their rows. *)
let bag ?item_row ?(hands = []) () =
  let page =
    menu Items (fun m ->
        { m with healing_tab = true; item_row; card_hands = hands })
  in
  { page with items = [ (Sp_plum, 6); (Revive_olive, 11) ] }

let at_sea = { nothing.field with at_sea = true }

let battle_scenes =
  [
    ( "collector-boost-max",
      battle ~acting:3 ~actor:Captured_party.fen_en ~cursor:(Skills 1)
        ~boost:Full () );
    ( "collector-skills",
      battle ~acting:3 ~actor:Captured_party.fen_en ~cursor:(Skills 1)
        ~boost:Unboosted () );
    ( "decoy-commands",
      battle ~acting:2 ~actor:Captured_party.ou_er_bei_ke ~cursor:(Commands 1)
        ~boost:Unboosted () );
    ("escaped", message Escaped);
    ("escaped-in-recording", message Escaped);
    ( "healer-boosted",
      battle ~acting:0 ~actor:Captured_party.bi_wu_si ~cursor:(Skills 0)
        ~boost:Partly () );
    ("healer-picks-ally", battle ~acting:0 ~ally:(front 1) ());
    ("healer-picks-collector", battle ~acting:0 ~ally:(front 3) ());
    ("money-received", battle ~acting:3 ~message:Money_received ());
    ("money-in-recording", battle ~acting:3 ~message:Money_received ());
    ( "netter-after-failed-escape",
      battle ~acting:1 ~actor:Captured_party.kosmos ~cursor:(Skills 0)
        ~boost:Unboosted () );
    ( "netter-skills",
      battle ~acting:1 ~actor:Captured_party.kosmos ~cursor:(Skills 3)
        ~boost:Unboosted () );
    ("no-escape", message Escape_failed);
    ("no-escape-in-recording", message Escape_failed);
    ("no-escape-second-try", message Escape_failed);
    ( "reserve-commands",
      battle ~acting:3
        ~fallen:[ back 3 ]
        ~actor:Captured_party.dai_li_ti_ya ~cursor:(Commands 5) ~boost:Unboosted
        () );
    ( "thief-in-front",
      battle ~acting:2
        ~fallen:[ back 3 ]
        ~actor:Captured_party.ke_er_sa_si ~cursor:(Commands 6) ~boost:Unboosted
        () );
    ( "turn-opens-in-skills",
      battle ~acting:3 ~actor:Captured_party.fen_en ~cursor:(Skills 1)
        ~boost:Unboosted () );
  ]

let field_scenes =
  let at field = { nothing with field } in
  let lookout = at { nothing.field with octopus_lookout = true } in
  [
    ("landing", at { nothing.field with boat = true });
    ("landing-second-round", at { nothing.field with boat = true });
    ("landing-with-place-name", at { nothing.field with boat = true });
    ("octopus-again", lookout);
    ("octopus", lookout);
    ("sea-can-land", at { at_sea with can_land = true });
    ("sea-can-land-near", at { at_sea with can_land = true });
    ("sea-can-land-second-round", at { at_sea with can_land = true });
    ("sea-near-place-name", at { at_sea with can_land = true });
    ("sea", at at_sea);
  ]

let menu_scenes =
  [
    ("formation-picked", formation (front 3));
    ("formation-second", formation (back 3));
    ("formation-swapped", formation (back 3));
    ("formation", formation (front 0));
    ("front-healed", recovery Captured_party.bi_wu_si ~hands:[ front 0 ]);
    ( "heal-targets",
      recovery Captured_party.bi_wu_si ~hands:[ front 0; front 2 ] );
    ("healer-row", recovery Captured_party.bi_wu_si);
    ("items-first-tab", menu Items Fun.id);
    ("items-tab", bag ());
    ("items-on-plum", bag ~item_row:6 ());
    ("items-on-large-plum", bag ~item_row:7 ());
    ("plum-target", bag ~hands:[ front 0 ] ());
    ("plum-used", bag ~hands:[ front 0 ] ());
    ("main-four-hurt", menu Main (fun m -> { m with main_row = Some 3 }));
    ("main-on-recovery", menu Main (fun m -> { m with main_row = Some 4 }));
    ("main-on-items", menu Main (fun m -> { m with main_row = Some 3 }));
    ( "revive-row-two-down",
      recovery Captured_party.xi_ya_sha ~on_first_skill:true );
    ( "revive-row-one-healed",
      recovery Captured_party.xi_ya_sha ~on_first_skill:true );
    ("revive-row", recovery Captured_party.xi_ya_sha ~on_first_skill:true);
    ("revive-target", recovery Captured_party.xi_ya_sha ~hands:[ front 3 ]);
    ("reviver-row", recovery Captured_party.xi_ya_sha);
    ("two-down", recovery Captured_party.xi_ya_sha ~hands:[ front 1 ]);
  ]

let other_scenes =
  List.map
    (fun name -> (name, nothing))
    [ "battle-opens"; "cave-path"; "title" ]

let load name = Scenes.load_scenes ("fixtures/" ^ name ^ ".probes.jsonl")

(* Every scene of the theme reads as expected, and none lacks an expectation. *)
let reads ~same fixture theme expected =
  let check frame want =
    let got = reading frame in
    if same got want then Ok () else Error ("read: " ^ text got)
  in
  let errors frames =
    match Scenes.check_theme ~theme ~frames ~expected ~check with
    | Ok () -> []
    | Error errors -> errors
  in
  let printer es = String.concat "\n" (List.map Scenes.format_theme_error es) in
  theme >:: fun _ ->
  assert_that (load fixture)
    (is_ok_and_holds (field errors (equal_to ~printer [])))

let every_theme ~same fixture =
  fixture
  >::: [
         reads ~same fixture "battle" battle_scenes;
         reads ~same fixture "field" field_scenes;
         reads ~same fixture "menu" menu_scenes;
         reads ~same fixture "other" other_scenes;
       ]

(* A tint can leave the panel unread (battle_panel.ml), but never wrong. *)
let same_but_unread_panel got want =
  let panel = if got.battle.panel = None then None else want.battle.panel in
  got = { want with battle = { want.battle with panel } }

(* The cards' names show on every menu scene and on no other. *)
let cards_only_on_the_menu fixture =
  let misread frames =
    List.filter_map
      (fun (frame : Scenes.scene_frame) ->
        let m : Effects.measurements =
          { seq = 0; t_ms = 0.; probes = frame.probes }
        in
        let read = Option.is_some (Party_cards.members ~party m) in
        if read = (frame.theme = "menu") then None else Some frame.path)
      frames
  in
  "party cards, " ^ fixture >:: fun _ ->
  assert_that (load fixture)
    (is_ok_and_holds
       (field misread (equal_to ~printer:(String.concat ", ") [])))

(* The padlock is on the player's card on every menu scene, wherever they stand,
   and on no other scene. The name is read with no list of words, so a letter may
   be off; it must still be close enough to match theirs. *)
let player_only_on_the_menu fixture =
  let expected (frame : Scenes.scene_frame) =
    if frame.theme <> "menu" then None
    else if Filename.basename frame.path = "formation-swapped.jpg" then
      Some (back 3, Some Captured_party.kosmos)
    else Some (front 1, Some Captured_party.kosmos)
  in
  let misread frames =
    List.filter_map
      (fun (frame : Scenes.scene_frame) ->
        let m : Effects.measurements =
          { seq = 0; t_ms = 0.; probes = frame.probes }
        in
        let read = Party_cards.player m in
        let known (who : Character.t) =
          Expected_words.find (Game_words.names party) who.name
        in
        if Option.map (fun (at, who) -> (at, known who)) read = expected frame
        then None
        else
          Some
            (frame.path ^ ": "
            ^ opt
                (fun (at, (who : Character.t)) ->
                  Party_place.text at ^ " " ^ who.name)
                read))
      frames
  in
  "the player's card, " ^ fixture >:: fun _ ->
  assert_that (load fixture)
    (is_ok_and_holds
       (field misread (equal_to ~printer:(String.concat ", ") [])))

(* The money reads on menu scenes only: in battle a member's HP is in its box. *)
let money_only_on_the_menu fixture =
  let misread frames =
    List.filter_map
      (fun (frame : Scenes.scene_frame) ->
        let m : Effects.measurements =
          { seq = 0; t_ms = 0.; probes = frame.probes }
        in
        match Party_cards.money ~party m with
        | Some money when frame.theme <> "menu" ->
            Some (Printf.sprintf "%s: %d" frame.path money)
        | _ -> None)
      frames
  in
  "money, " ^ fixture >:: fun _ ->
  assert_that (load fixture)
    (is_ok_and_holds
       (field misread (equal_to ~printer:(String.concat ", ") [])))

(* A picture scoring in this band would make the 0.75 threshold a guess. The
   hands do on battle frames, but are read only on their own page, so they are
   split by the page instead of by the score; a high "no" is another page's
   hand at that spot. *)
let margin = (0.7, 0.8)
let is_hand id = String.ends_with ~suffix:"_hand" id

let shows frame id score =
  let menu = (reading frame).menu in
  match id with
  | "octopath0.menu.main_hand" -> menu.main_row <> None
  | "octopath0.menu.skill_hand" -> menu.on_first_skill
  | "octopath0.menu.item_hand" -> menu.item_row <> None
  | _ -> score >= 0.75

(* Prints, for each picture, its weakest score where it shows and its strongest
   where it does not, over the scenes and their shifted copies. *)
let headroom _ =
  let scores =
    List.concat_map
      (fun name ->
        Result.value ~default:[] (load name)
        |> List.concat_map (fun (f : Scenes.scene_frame) ->
               List.filter_map
                 (function
                   | id, Wire.Template_ncc { score; _ } ->
                       Some (id, (shows f id score, score, f.path))
                   | _ -> None)
                 f.probes))
      [ "scenes"; "shifted" ]
  in
  let print id =
    let mine =
      List.filter_map (fun (i, s) -> if i = id then Some s else None) scores
    in
    let yes, no = List.partition (fun (shown, _, _) -> shown) mine in
    let scored = List.map (fun (_, score, path) -> (score, path)) in
    let best pick = function
      | [] -> "none"
      | s :: rest ->
          let score, path = List.fold_left pick s rest in
          Printf.sprintf "%.3f (%s)" score path
    in
    Printf.printf "headroom %s: weakest yes %s, strongest no %s\n" id
      (best min (scored yes))
      (best max (scored no))
  in
  List.iter print (List.sort_uniq compare (List.map fst scores));
  let close =
    List.filter
      (fun (id, (_, score, _)) ->
        (not (is_hand id)) && score > fst margin && score < snd margin)
      scores
    |> List.map (fun (id, (_, score, path)) ->
           Printf.sprintf "%s %.3f on %s" id score path)
  in
  assert_that close (equal_to ~printer:(String.concat "\n") [])

let () =
  run_test_tt_main
    ("octopath0 scenes"
    >::: [
           every_theme ~same:( = ) "scenes";
           every_theme ~same:same_but_unread_panel "shifted";
           cards_only_on_the_menu "scenes";
           cards_only_on_the_menu "shifted";
           player_only_on_the_menu "scenes";
           player_only_on_the_menu "shifted";
           money_only_on_the_menu "scenes";
           money_only_on_the_menu "shifted";
           "headroom" >:: headroom;
         ])

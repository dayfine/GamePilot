(* Ctl_readers: the table gamepilot ctl read NAME looks a reader up in, and
   every reader run as ctl runs it, on real Switch captures (the readers' own
   fixtures under games/pokemon/frlg/readers/test/fixtures/). The fake handler
   stands in for the daemon: it tracks subscribed probe IDs, filters every Read
   and Await frame strictly to those subscribed IDs, and answers template
   uploads/matches for text-line probes. *)

open OUnit2
open Matchers
module C = Frlg_ctl_readers.Ctl_readers

let fixture_dir = "../../readers/test/fixtures/"

let read_fixture name =
  lazy (Image_probe_fixtures.read_image_probes (fixture_dir ^ name))

let switch_frames = read_fixture "switch.probes.jsonl"
let battle_frames = read_fixture "battle.switch.probes.jsonl"
let menu_frames = read_fixture "menus.switch.probes.jsonl"
let card_frames = read_fixture "card.switch.probes.jsonl"

let frame frames image =
  match List.assoc_opt image (Lazy.force frames) with
  | Some probes -> probes
  | None -> failwith ("no fixture " ^ image)

let far_off = 0.3

(* Synthetic Template_match results for any currently subscribed template probe
   not already present in the fixture frame: score 0.0 when listed in
   [text_matches], [far_off] otherwise. *)
let template_probes ~subscribed ~text_matches existing =
  List.filter_map
    (fun id ->
      if String.contains id '/' && not (List.mem_assoc id existing) then
        let score = if List.mem id text_matches then 0.0 else far_off in
        Some (id, Wire.Template_match { score; x = 0.; y = 0. })
      else None)
    subscribed

(* Runs [f] with a fake daemon handler that filters [frame]'s probes strictly
   by the currently subscribed probe IDs. Returns [(result, leftover_ids,
   had_duplicate_subscribe)]. *)
let on_opt ?(text_matches = []) (frame : Effects.measurements option) f =
  let subscribed = ref [] in
  let had_dup = ref false in
  let filtered_frame () =
    Option.map
      (fun (m : Effects.measurements) ->
        let kept =
          List.filter (fun (id, _) -> List.mem id !subscribed) m.probes
        in
        let templates =
          template_probes ~subscribed:!subscribed ~text_matches kept
        in
        { m with probes = kept @ templates })
      frame
  in
  let result =
    Effect.Deep.match_with f ()
      {
        retc = Fun.id;
        exnc = raise;
        effc =
          (fun (type a) (eff : a Effect.t) ->
            match eff with
            | Effects.Read ->
                Some
                  (fun (k : (a, _) Effect.Deep.continuation) ->
                    Effect.Deep.continue k (filtered_frame ()))
            | Effects.Await (pred, _timeout_ms) ->
                Some
                  (fun (k : (a, _) Effect.Deep.continuation) ->
                    let ans =
                      match filtered_frame () with
                      | Some m when pred m -> Effects.Holds m
                      | _ -> Effects.Timeout
                    in
                    Effect.Deep.continue k ans)
            | Effects.Upload_template png ->
                Some
                  (fun (k : (a, _) Effect.Deep.continuation) ->
                    Effect.Deep.continue k (Digest.to_hex (Digest.string png)))
            | Effects.Subscribe ps ->
                Some
                  (fun (k : (a, _) Effect.Deep.continuation) ->
                    let ids = List.map (fun (p : Wire.probe_spec) -> p.id) ps in
                    let unique = List.sort_uniq String.compare ids in
                    if List.length unique <> List.length ids then
                      had_dup := true;
                    subscribed := ids @ !subscribed;
                    Effect.Deep.continue k ids)
            | Effects.Unsubscribe ids ->
                Some
                  (fun (k : (a, _) Effect.Deep.continuation) ->
                    subscribed :=
                      List.filter (fun id -> not (List.mem id ids)) !subscribed;
                    Effect.Deep.continue k ids)
            | _ -> None);
      }
  in
  (result, !subscribed, !had_dup)

let whole_frame : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

let reader name =
  match List.find_opt (fun (r : C.reader) -> r.name = name) C.all with
  | Some r -> r
  | None -> failwith ("no reader " ^ name)

let run_reader ?text_matches name frames image =
  let m : Effects.measurements =
    { seq = 1; t_ms = 0.; probes = frame frames image }
  in
  let pairs, leftover, had_dup =
    on_opt ?text_matches (Some m) (fun () ->
        (reader name).read ~picture:whole_frame)
  in
  assert_that (List.length leftover) (equal_to ~printer:string_of_int 0);
  assert_that had_dup (equal_to ~printer:string_of_bool false);
  pairs

let names = List.map (fun (r : C.reader) -> r.name) C.all
let text = equal_to ~printer:Fun.id

(* Reader [name] on fixture [image] prints [key: value]. *)
let reads ?text_matches name frames image key value =
  name ^ " " ^ key ^ " on " ^ image >:: fun _ ->
  assert_that
    (List.assoc_opt key (run_reader ?text_matches name frames image))
    (is_some_and (text value))

let arrow = "AdvanceWhiteDialogDetector/English-Bulba_True__dialog-arrow.png"
let choice = "AdvanceWhiteDialogDetector/Eng-Select_False__dialog-choice.png"
let corridor = "WhiteDialogDetector/SSAnne1F_Corridor_False__none.png"
let menu_none = "Bag/Overworld_Route24_False__none.png"
let start_row4 = "captures/pr6_start__start4.png"

let party_held =
  "Party/Party_6_With_Held_Items__party-slot4-members6-held1-held4.png"

let summary_p1 = "captures/sm3_s1__summary1-shiny.png"
let summary_p2 = "captures/sm3_s2__summary2-shiny.png"
let summary_p3 = "captures/sm3_s3__summary3.png"
let battle_menu_img = "AutoStoryBattle/MtMoon1F_HpGreen_45of45__menu-battle.png"

let battle_text_img =
  "BattleTextBoxDetector/Route1_Opening_True__textbox-battle.png"

let battle_level_up_img = "BattleLevelUpReader/charizard_1__battle.png"
let battle_moves_img = "BattleMoveSelectionArrow/MoveArrow-TopLeft__battle.png"

let move_learn_img =
  "AutoStoryBattle/Miguel_DeleteMoveForBite_YesNo_True__yesno-learn.png"

let use_next_img = "articuno-catch-20261130/use-next__yesno.jpg"
let load_menu_img = "console-b-20261123/load-menu__loadmenu.png"
let overworld_img = "console-b-20261123/pallet-overworld__none.png"
let bag_items_img = "Bag/Items_Scrolled_True__bag-items-row3.png"
let bag_item_menu_img = "captures/tmcase-04-tmcase-after-A__bag-itemmenu.png"

let card_front_img =
  "trainer-card-2026-11-24/a-plus-2000ms__card-earned1-earned2-earned3-earned4-earned5-earned6-earned7-earned8-stars1.png"

let card_none_img = "trainer-card-2026-11-24/overworld__none.png"

let start_menu_matches =
  [
    "start_menu_name.0/POKéDEX";
    "start_menu_name.1/POKéMON";
    "start_menu_name.2/BAG";
    "start_menu_name.4/SAVE";
    "start_menu_name.5/OPTION";
    "start_menu_name.6/EXIT";
  ]

let () =
  run_test_tt_main
    ("ctl_readers"
    >::: [
           ( "no two readers share a name" >:: fun _ ->
             assert_that
               (List.length (List.sort_uniq compare names))
               (equal_to ~printer:string_of_int (List.length names)) );
           ( "every reader says what it prints" >:: fun _ ->
             assert_that C.all
               (each (field (fun (r : C.reader) -> r.doc) (not_ (text "")))) );
           ( "no frame from the daemon reports a frame field" >:: fun _ ->
             let got, leftover, _ =
               on_opt None (fun () ->
                   (reader "dialog").read ~picture:whole_frame)
             in
             assert_that
               (List.assoc_opt "frame" got)
               (is_some_and (text "none from the daemon"));
             assert_that (List.length leftover)
               (equal_to ~printer:string_of_int 0) );
           (* start_menu *)
           reads ~text_matches:start_menu_matches "start_menu" menu_frames
             start_row4 "open" "yes";
           reads ~text_matches:start_menu_matches "start_menu" menu_frames
             start_row4 "cursor_row" "4";
           reads ~text_matches:start_menu_matches "start_menu" menu_frames
             start_row4 "rows"
             "POKéDEX | POKéMON | BAG | - | SAVE | OPTION | EXIT";
           reads "start_menu" menu_frames menu_none "open" "no";
           reads "start_menu" menu_frames menu_none "cursor_row" "none";
           ( "start_menu omits rows when closed" >:: fun _ ->
             assert_that
               (List.assoc_opt "rows"
                  (run_reader "start_menu" menu_frames menu_none))
               is_none );
           (* dialog *)
           reads "dialog" switch_frames arrow "text_box" "yes";
           reads "dialog" switch_frames arrow "advance_arrow" "yes";
           reads "dialog" switch_frames choice "yes_no_box" "yes";
           reads "dialog" switch_frames choice "yes_no_cursor" "YES";
           reads "dialog" switch_frames corridor "text_box" "no";
           (* party_menu *)
           reads "party_menu" menu_frames party_held "open" "yes";
           reads "party_menu" menu_frames party_held "layout" "single";
           reads "party_menu" menu_frames party_held "members" "6";
           reads "party_menu" menu_frames party_held "selected_slot" "4";
           reads "party_menu" menu_frames party_held "marks"
             "held none none held none none";
           reads "party_menu" menu_frames menu_none "open" "no";
           reads "party_menu" menu_frames menu_none "layout" "none";
           (* summary *)
           reads
             ~text_matches:[ "summary_species/SQUIRTLE" ]
             "summary" menu_frames summary_p1 "page" "1";
           reads
             ~text_matches:[ "summary_species/SQUIRTLE" ]
             "summary" menu_frames summary_p1 "species" "squirtle";
           reads "summary" menu_frames summary_p2 "page" "2";
           reads
             ~text_matches:
               [ "summary_move.0/TACKLE"; "summary_move.1/TAIL WHIP" ]
             "summary" menu_frames summary_p3 "page" "3";
           reads
             ~text_matches:
               [ "summary_move.0/TACKLE"; "summary_move.1/TAIL WHIP" ]
             "summary" menu_frames summary_p3 "moves"
             "tackle | tail-whip | - | -";
           reads "summary" menu_frames menu_none "page" "none";
           (* battle *)
           reads "battle" switch_frames battle_menu_img "battle" "yes";
           reads "battle" switch_frames battle_menu_img "battle_menu" "yes";
           reads "battle" switch_frames battle_menu_img "player_box" "yes";
           reads "battle" switch_frames battle_menu_img "foe_box" "yes";
           reads "battle" switch_frames battle_text_img "text_box" "yes";
           reads "battle" switch_frames battle_level_up_img "level_up_box" "yes";
           reads "battle" switch_frames battle_moves_img "move_menu" "yes";
           reads "battle" switch_frames corridor "battle" "no";
           (* yes_no: battle move-learn and use-next fallback need
              Battle_screen.probes, and dialog cursor needs Dialog.probes
              ("dialog.selection"). *)
           reads "yes_no" battle_frames move_learn_img "battle_yes_no_box" "yes";
           reads "yes_no" battle_frames move_learn_img "move_learn" "yes";
           reads "yes_no" battle_frames move_learn_img "cursor" "none";
           reads "yes_no" battle_frames use_next_img "battle_yes_no_box" "yes";
           reads "yes_no" battle_frames use_next_img "move_learn" "no";
           reads "yes_no" switch_frames choice "cursor" "YES";
           reads "yes_no" switch_frames choice "battle_yes_no_box" "no";
           reads "yes_no" switch_frames choice "move_learn" "no";
           reads "yes_no" switch_frames corridor "battle_yes_no_box" "no";
           reads "yes_no" switch_frames corridor "move_learn" "no";
           reads "yes_no" switch_frames corridor "cursor" "none";
           (* load_menu *)
           reads "load_menu" switch_frames load_menu_img "open" "yes";
           reads "load_menu" switch_frames overworld_img "open" "no";
           (* bag *)
           reads "bag" menu_frames bag_items_img "open" "yes";
           reads "bag" menu_frames bag_items_img "item_menu" "no";
           reads "bag" menu_frames bag_items_img "pocket" "items";
           reads "bag" menu_frames bag_items_img "cursor_row" "3";
           reads "bag" menu_frames bag_item_menu_img "item_menu" "yes";
           reads "bag" menu_frames menu_none "open" "no";
           reads "bag" menu_frames menu_none "pocket" "none";
           reads "bag" menu_frames menu_none "cursor_row" "none";
           (* trainer_card *)
           reads "trainer_card" card_frames card_front_img "front" "yes";
           reads "trainer_card" card_frames card_front_img "read"
             "8 badges (boulder, cascade, thunder, rainbow, soul, marsh, \
              volcano, earth), 1 star";
           reads "trainer_card" card_frames card_none_img "front" "no";
           reads "trainer_card" card_frames card_none_img "read" "none";
         ])

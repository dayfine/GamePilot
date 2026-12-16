open OUnit2
open Matchers
module TC = Frlg_readers.Trade_center

let rgb r g b : Wire.rgb = { r; g; b }

let stats id ~r ~g ~b ?(sd = 1.) () =
  (id, Wire.Color_stats { mean = rgb r g b; stddev = rgb sd sd sd })

let count id ~share ?mean () = (id, Wire.Color_count { fraction = share; mean })
let frame probes : Effects.measurements = { seq = 1; t_ms = 100.; probes }

let header_probes =
  [
    stats TC.header_left_id ~r:38. ~g:118. ~b:212. ();
    stats TC.header_right_id ~r:40. ~g:120. ~b:210. ();
  ]

let unselected_slots =
  List.init 6 (fun i ->
      stats (TC.slot_probe_id (i + 1)) ~r:80. ~g:120. ~b:170. ())
  @ [ stats TC.cancel_probe_id ~r:80. ~g:120. ~b:170. () ]

let highlight_id id = stats id ~r:240. ~g:110. ~b:50. ()

let trade_table_frame ?cursor () =
  let slots =
    match cursor with
    | None -> unselected_slots
    | Some (TC.Slot n) ->
        let target = TC.slot_probe_id n in
        List.map
          (fun ((id, _) as p) -> if id = target then highlight_id id else p)
          unselected_slots
    | Some TC.Cancel ->
        List.map
          (fun ((id, _) as p) ->
            if id = TC.cancel_probe_id then highlight_id id else p)
          unselected_slots
  in
  frame (header_probes @ slots)

let dialog_box_probes =
  [
    stats "dialog.right" ~r:250. ~g:250. ~b:250. ();
    stats "dialog.top" ~r:250. ~g:250. ~b:250. ();
    stats "dialog.bottom" ~r:250. ~g:250. ~b:250. ();
    stats "dialog.frame" ~r:210. ~g:215. ~b:220. ();
  ]

let yes_no_probes ~is_yes =
  [
    stats "dialog.selection" ~r:250. ~g:250. ~b:250. ();
    count "dialog.yes_no.row0" ~share:(if is_yes then 0.25 else 0.0) ();
    count "dialog.yes_no.row1" ~share:(if is_yes then 0.0 else 0.25) ();
  ]

let evolution_probes =
  [
    stats "battle.box.top" ~r:40. ~g:81. ~b:106. ();
    stats "battle.box.right" ~r:40. ~g:81. ~b:106. ();
    stats "battle.box.line" ~r:250. ~g:250. ~b:250. ();
    stats "battle.box.gold" ~r:210. ~g:166. ~b:50. ();
  ]

let test_trade_table_slots_and_cancel _ =
  for slot = 1 to 6 do
    let m = trade_table_frame ~cursor:(TC.Slot slot) () in
    assert_that (TC.trade_table_shows m) (equal_to true);
    assert_that (TC.highlighted_cursor m) (equal_to (Some (TC.Slot slot)));
    assert_that (TC.classify m)
      (equal_to (TC.Trade_table (Some (TC.Slot slot))))
  done;
  let cancel_m = trade_table_frame ~cursor:TC.Cancel () in
  assert_that (TC.highlighted_cursor cancel_m) (equal_to (Some TC.Cancel));
  assert_that (TC.classify cancel_m)
    (equal_to (TC.Trade_table (Some TC.Cancel)))

let test_trade_table_unhighlighted_or_tied _ =
  let plain = trade_table_frame () in
  assert_that (TC.classify plain) (equal_to (TC.Trade_table None));
  let tied =
    frame
      (header_probes
      @ [ highlight_id (TC.slot_probe_id 1); highlight_id (TC.slot_probe_id 2) ]
      )
  in
  assert_that (TC.highlighted_cursor tied) (equal_to None);
  assert_that (TC.classify tied) (equal_to (TC.Trade_table None))

let test_action_menu_summary_and_trade _ =
  let summary_m =
    frame
      (header_probes
      @ [
          stats TC.action_box_id ~r:250. ~g:250. ~b:250. ();
          count "trade_center.action.row0" ~share:0.25 ();
          count "trade_center.action.row1" ~share:0.0 ();
        ])
  in
  assert_that (TC.action_menu_shows summary_m) (equal_to true);
  assert_that (TC.action_menu_choice summary_m) (equal_to (Some TC.Summary));
  assert_that (TC.classify summary_m)
    (equal_to (TC.Action_menu (Some TC.Summary)));
  let trade_m =
    frame
      (header_probes
      @ [
          stats TC.action_box_id ~r:250. ~g:250. ~b:250. ();
          count "trade_center.action.row0" ~share:0.0 ();
          count "trade_center.action.row1" ~share:0.28 ();
        ])
  in
  assert_that (TC.action_menu_choice trade_m) (equal_to (Some TC.Trade));
  assert_that (TC.classify trade_m) (equal_to (TC.Action_menu (Some TC.Trade)));
  let unreadable_m =
    frame (header_probes @ [ stats TC.action_box_id ~r:250. ~g:250. ~b:250. () ])
  in
  assert_that (TC.classify unreadable_m) (equal_to (TC.Action_menu None))

let test_confirm_yes_no_over_trade_table _ =
  let yes_m =
    frame (header_probes @ dialog_box_probes @ yes_no_probes ~is_yes:true)
  in
  assert_that (TC.confirm_yes_no yes_m) (equal_to (Some true));
  assert_that (TC.classify yes_m) (equal_to (TC.Confirm_yes_no (Some true)));
  let no_m =
    frame (header_probes @ dialog_box_probes @ yes_no_probes ~is_yes:false)
  in
  assert_that (TC.confirm_yes_no no_m) (equal_to (Some false));
  assert_that (TC.classify no_m) (equal_to (TC.Confirm_yes_no (Some false)))

let test_evolution_and_dialogs _ =
  let evo_m = frame evolution_probes in
  assert_that (TC.evolution_shows evo_m) (equal_to true);
  assert_that (TC.classify evo_m) (equal_to TC.Evolution);
  let arrow_dialog =
    frame
      (dialog_box_probes
      @ [ count "dialog.arrow" ~share:0.02 ~mean:(rgb 230. 30. 30.) () ])
  in
  assert_that (TC.classify arrow_dialog)
    (equal_to (TC.Dialog_prompt { advance_arrow = true; yes_no = None }));
  let standby_dialog = frame dialog_box_probes in
  assert_that
    (TC.classify standby_dialog)
    (equal_to (TC.Dialog_prompt { advance_arrow = false; yes_no = None }));
  let receptionist_yes =
    frame (dialog_box_probes @ yes_no_probes ~is_yes:true)
  in
  assert_that
    (TC.classify receptionist_yes)
    (equal_to (TC.Dialog_prompt { advance_arrow = false; yes_no = Some true }))

let test_negative_cases_and_probes_unique _ =
  let black =
    frame [ stats Frlg_readers.Screen_facts.fade_id ~r:0. ~g:0. ~b:0. () ]
  in
  assert_that (TC.classify black) (equal_to TC.Black_fade);
  let overworld =
    frame
      [
        stats TC.header_left_id ~r:110. ~g:180. ~b:90. ();
        stats TC.header_right_id ~r:110. ~g:180. ~b:90. ();
        stats Frlg_readers.Screen_facts.fade_id ~r:120. ~g:170. ~b:100. ();
      ]
  in
  assert_that (TC.trade_table_shows overworld) (equal_to false);
  assert_that (TC.classify overworld) (equal_to TC.Other);
  assert_that (TC.classify (frame [])) (equal_to TC.Other);
  let ids = List.map (fun (p : Wire.probe_spec) -> p.id) TC.probes in
  let unique_ids = List.sort_uniq String.compare ids in
  assert_that (List.length ids)
    (equal_to ~printer:string_of_int (List.length unique_ids))

let () =
  run_test_tt_main
    ("Trade_center"
    >::: [
           "trade_table_slots_and_cancel" >:: test_trade_table_slots_and_cancel;
           "trade_table_unhighlighted_or_tied"
           >:: test_trade_table_unhighlighted_or_tied;
           "action_menu_summary_and_trade"
           >:: test_action_menu_summary_and_trade;
           "confirm_yes_no_over_trade_table"
           >:: test_confirm_yes_no_over_trade_table;
           "evolution_and_dialogs" >:: test_evolution_and_dialogs;
           "negative_cases_and_probes_unique"
           >:: test_negative_cases_and_probes_unique;
         ])

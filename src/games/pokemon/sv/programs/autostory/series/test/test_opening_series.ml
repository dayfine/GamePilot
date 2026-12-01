(* new_game: console A's wire log of a 00.00-new-game pass on Scarlet
   (2026-11-30: Traditional Chinese, look 7, "Kosmos", Scarlet launched from
   HOME's first tile), replayed through the series' replay with the run's
   options; settings: its wire log of
   01.01-options's second pass (2026-11-30: the save, the 17 rows already set
   by the first, the save prompt answered Yes); map_tutorial: 01.02-map-tutorial's
   fourth pass in a row (2026-11-30: the save, the house's walks and talks, the Rotom
   Phone, the map's tutorial and fixed view); pick_starter: 01.03-pick-starter's
   third pass in a row on its final code (2026-11-30: the save, the camera
   turned by the minimap's N, the walk to Nemona's house, Fuecoco, the auto-heal
   tutorial, the moves swapped); nemona_battle: 01.04-nemona-battle's third
   pass in a row (2026-11-30: the save, the camera turned three times by the
   minimap's N, the walk to the beach, Nemona's dialog, the battle mashed
   through, the main menu opened); mom_sandwich: 01.05-mom-sandwich's third
   pass in a row (2026-11-30: the save, two camera turns, the walk up the
   stairs to the gate, Mom's talk, the main menu opened).

   The others: the actual wire logs of gamepilot run sv.autostory using
   --replay video and the fake board. Both videos show the Packages glyph on a synthetic 720p
   background. In opening it clears after the first move. In still_seated it
   remains, and the final request saves the failure frame (path redacted). *)
open OUnit2
module Runs = Sv_autostory_series.Runs

let plan_dir = "../../plans"
let plan = Filename.concat plan_dir "00.01-opening-movie.plan.json"
let new_game_plan = Filename.concat plan_dir "00.00-new-game.plan.json"
let settings_plan = Filename.concat plan_dir "01.01-options.plan.json"
let map_tutorial_plan = Filename.concat plan_dir "01.02-map-tutorial.plan.json"
let pick_starter_plan = Filename.concat plan_dir "01.03-pick-starter.plan.json"
let mom_sandwich_plan = Filename.concat plan_dir "01.05-mom-sandwich.plan.json"

let nemona_battle_plan =
  Filename.concat plan_dir "01.04-nemona-battle.plan.json"

let replay ?(plan = plan) ?(options = []) log code _ =
  match Runs.replay log plan options with
  | Ok actual -> assert_equal ~printer:string_of_int code actual
  | Error message -> assert_failure message

let no_repeat _ =
  let flags =
    match Run_flags.parse_no_game_flags [ "--runs"; "2" ] with
    | Ok flags -> flags
    | Error e -> assert_failure e
  in
  let result =
    Runs.run_series ~program:[] ~options:Run_options.none
      ~viewport:(Ok (Some "native")) plan_dir flags
  in
  assert_equal
    (Error
       "SV opening precedes the first save: each trial needs a separately \
        prepared new game")
    result

let () =
  run_test_tt_main
    ("SV opening series"
    >::: [
           "recorded new game"
           >:: replay ~plan:new_game_plan
                 ~options:[ "game=scarlet"; "language=zh-Hant"; "look=7" ]
                 "new_game.wire.jsonl" 0;
           "recorded settings"
           >:: replay ~plan:settings_plan "settings.wire.jsonl" 0;
           "recorded map tutorial"
           >:: replay ~plan:map_tutorial_plan "map_tutorial.wire.jsonl" 0;
           "recorded pick starter"
           >:: replay ~plan:pick_starter_plan "pick_starter.wire.jsonl" 0;
           "recorded Nemona battle"
           >:: replay ~plan:nemona_battle_plan "nemona_battle.wire.jsonl" 0;
           "recorded Mom's sandwich"
           >:: replay ~plan:mom_sandwich_plan "mom_sandwich.wire.jsonl" 0;
           "recorded pass" >:: replay "opening.wire.jsonl" 0;
           "recorded lost stand" >:: replay "still_seated.wire.jsonl" 1;
           "pre-save repeat refused before backend setup" >:: no_repeat;
         ])

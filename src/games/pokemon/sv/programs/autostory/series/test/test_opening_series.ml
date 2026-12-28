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
   stairs to the gate, Mom's talk, the main menu opened); mystery_cry:
   01.07-mystery-cry's Violet pass (2026-12-01: unpacked minimap legs over
   poco_path.pgm, fleeing two wild encounters mid-route, the mysterious cry
   dialog, the main menu opened and saved); rescue_legendary:
   01.08-rescue-legendary's Scarlet pass (2026-12-01: cliff_lookout minimap
   leg, fall to beach, feeding Mom's Sandwich from Key Items, Inlet Grotto
   cave navigation past Houndour wave and Houndoom escape, main menu opened);
   arven_battle: 01.09-arven-battle's Violet pass (2026-12-01: minimap leg
   from cave exit to Lighthouse base, Arven's battle and Poké Ball cutscene,
   main menu opened and saved); lighthouse_nemona: 01.10-lighthouse-nemona's
   Scarlet pass (2026-12-01: enter Lighthouse door, climb to roof, turn to
   50.03 deg, talk to Nemona, main menu opened); los_platos: 01.11-los-platos's
   Violet pass (2026-12-01: exit Lighthouse roof, four unpacked minimap legs
   over los_platos_mesagoza.pgm with mid-bridge wild-battle flee recovery,
   Nemona's Let's Go tutorial, main menu opened and saved); mesagoza_south:
   01.12-mesagoza-south's Violet pass (2026-12-02: five unpacked minimap legs
   over los_platos_mesagoza.pgm from Los Platos Pokécenter to Mesagoza South
   with wild-battle flee recovery, main menu opened and saved); nemona_mesagoza:
   01.13-nemona-mesagoza's Violet pass (2026-12-02: two unpacked minimap legs
   over los_platos_mesagoza.pgm onto the south bridge to the Mesagoza South Gate,
   Nemona's gate battle and Mesagoza entrance cutscene, main menu opened and
   saved); team_star: 01.14-team-star's Scarlet pass (2026-12-02: five unpacked
   minimap legs over los_platos_mesagoza.pgm up Mesagoza Plaza and the grand
   staircase to Team Star, both Grunt battles and Tera Orb tutorial, main menu
   opened and saved); jacq_classroom: 01.15-jacq-classroom's Scarlet pass
   (2026-12-02: climb grand staircase and courtyard into Naranja Academy,
   classroom intro with Nemona, Clavell, and Jacq, main menu opened and saved);
   arven_cafeteria: 01.16-arven-cafeteria's Scarlet pass (2026-12-02: leave
   classroom, enter Cafeteria, walk to Arven, receive Path of Legends, main menu
   opened and saved); staff_room: 01.17-staff-room's Scarlet pass (2026-12-02:
   dialog_race backwards to Cassiopeia, kiosk to Staff Room Row 1, Geeta and
   Nemona Victory Road talk, main menu opened and saved); directors_office:
   01.18-directors-office's Scarlet pass (2026-12-02: leave Staff Room, enter
   Director's Office Row 0, Clavell and Professor Area Zero talk, main menu
   opened and saved); dorm: 01.19-dorm's Violet pass (2026-12-02: leave
   Director's Office, Nemona talk to dorm, walk to bed, sleep time-skip until
   Treasure Hunt day, main menu opened and saved); treasure_hunt:
   01.20-treasure-hunt's Scarlet pass (2026-12-02: exit dorm to schoolyard,
   dialog_race to Nemona/Arven/Cassiopeia, Treasure Hunt launch and ride
   tutorial, + to mount Koraidon for the first time, main menu opened and
   saved); mesagoza_west_gate: 02.01-mesagoza-west-gate's Scarlet pass
   (2026-12-02: unpacked minimap legs over mesagoza_cortondo.pgm through
   Mesagoza West to the West Gate double doors, Rotom Phone call, exit through
   West Gate to the Mesagoza West Gate flypoint, main menu opened and saved);
   south_province_area_two: 02.02-south-province-area-two's Scarlet pass
   (2026-12-02: mount Koraidon, unpacked ride legs over mesagoza_cortondo.pgm
   with mid-ride wild-battle flee recovery along the South Province Area Two
   dirt road to the Pokécenter plaza, dismount, main menu opened and saved).
   The three on foot with a wild-battle flee replay up to that battle; the
   logs that mount (South Province Area Two, Cortondo East, Olive Roll
   Trainer 1, Cortondo Gym entry) replay up to their first Plus, where a
   travel change now reads the main menu first.
   cortondo_east: 02.03-cortondo-east's Violet pass (2026-12-02: mount
   Miraidon, eight unpacked ride legs over mesagoza_cortondo.pgm north and
   west along the olive-field road to Cortondo East Pokécenter, dismount,
   main menu opened and saved); cortondo_gym_reception:
   02.04-cortondo-gym-reception's Violet pass (2026-12-02: unpacked map legs
   along Cortondo main avenue to the Gym patio, enter Gym, Nemona talk,
   receptionist talk cleared with B, exit Gym, walk west to Cortondo West
   Pokécenter, main menu opened and saved); cortondo_gym_entry:
   02.08-cortondo-gym-entry's pass (2026-12-03: reloaded from save, healed at
   Cortondo East Pokécenter, stepped onto the avenue, mounted ride, rode west
   and south into Cortondo Gym doors via enter_door, main menu opened and
   saved); cortondo_gym_battle: 02.09-cortondo-gym-battle's pass (2026-12-03:
   talked to Gym receptionist, defeated Katy for the Bug Badge with turn-1
   Terastallize and Potion heal, exited Gym, main menu opened).

   The others: the actual wire logs of gamepilot run sv.autostory using
   --replay video and the fake board. Both videos show the Packages glyph on a synthetic 720p
   background. In opening it clears after the first move. In still_seated it
   remains, and the final request saves the failure frame (path redacted). *)
open OUnit2
open Matchers
module Runs = Sv_autostory_series.Runs

let plan_dir = "../../plans"
let plan = Filename.concat plan_dir "00.01-opening-movie.plan.json"
let new_game_plan = Filename.concat plan_dir "00.00-new-game.plan.json"
let settings_plan = Filename.concat plan_dir "01.01-options.plan.json"
let map_tutorial_plan = Filename.concat plan_dir "01.02-map-tutorial.plan.json"
let pick_starter_plan = Filename.concat plan_dir "01.03-pick-starter.plan.json"
let mom_sandwich_plan = Filename.concat plan_dir "01.05-mom-sandwich.plan.json"
let mystery_cry_plan = Filename.concat plan_dir "01.07-mystery-cry.plan.json"

let rescue_legendary_plan =
  Filename.concat plan_dir "01.08-rescue-legendary.plan.json"

let arven_battle_plan = Filename.concat plan_dir "01.09-arven-battle.plan.json"

let lighthouse_nemona_plan =
  Filename.concat plan_dir "01.10-lighthouse-nemona.plan.json"

let los_platos_plan = Filename.concat plan_dir "01.11-los-platos.plan.json"

let mesagoza_south_plan =
  Filename.concat plan_dir "01.12-mesagoza-south.plan.json"

let nemona_mesagoza_plan =
  Filename.concat plan_dir "01.13-nemona-mesagoza.plan.json"

let team_star_plan = Filename.concat plan_dir "01.14-team-star.plan.json"

let jacq_classroom_plan =
  Filename.concat plan_dir "01.15-jacq-classroom.plan.json"

let arven_cafeteria_plan =
  Filename.concat plan_dir "01.16-arven-cafeteria.plan.json"

let staff_room_plan = Filename.concat plan_dir "01.17-staff-room.plan.json"

let directors_office_plan =
  Filename.concat plan_dir "01.18-directors-office.plan.json"

let dorm_plan = Filename.concat plan_dir "01.19-dorm.plan.json"

let treasure_hunt_plan =
  Filename.concat plan_dir "01.20-treasure-hunt.plan.json"

let mesagoza_west_gate_plan =
  Filename.concat plan_dir "02.01-mesagoza-west-gate.plan.json"

let south_province_area_two_plan =
  Filename.concat plan_dir "02.02-south-province-area-two.plan.json"

let cortondo_east_plan =
  Filename.concat plan_dir "02.03-cortondo-east.plan.json"

let cortondo_gym_reception_plan =
  Filename.concat plan_dir "02.04-cortondo-gym-reception.plan.json"

let olive_roll_trainer_1_plan =
  Filename.concat plan_dir "02.05-olive-roll-trainer-1.plan.json"

let olive_roll_trainer_2_plan =
  Filename.concat plan_dir "02.06-olive-roll-trainer-2.plan.json"

let cortondo_gym_entry_plan =
  Filename.concat plan_dir "02.08-cortondo-gym-entry.plan.json"

let cortondo_gym_battle_plan =
  Filename.concat plan_dir "02.09-cortondo-gym-battle.plan.json"

(* A fly between regions and a ride through a door, outside the story's
   plans: console A's three passes in a row of this probe on Scarlet
   (2026-12-05), from the Blueberry Academy bridge, flying to Naranja/Uva
   Academy (one R, the region read as Paldea, the cursor from Area Zero),
   mounting, riding north and pushing through the front doors; the first
   pass's wire log, which started without a reload. The fly now reads the menu
   at the map's cursor (Sv_readers.Map_place_menu), whose probes these logs
   predate: both replays diverge at the fly's subscribe until a console pass
   records them again. *)
let fly_blueberry_to_academy_plan = "fly_blueberry_to_academy.plan.json"

(* One walk by ride that mounts itself: console A's pass of this probe on
   Scarlet (zh-Hant, 2026-12-05) from the Blueberry Academy bridge on foot,
   flying to Naranja/Uva Academy, then a single walk by ride (Plus, 1.5 s, the
   camera to north, the stairs, the front doors), ending on foot in the
   Entrance Hall with no Plus after the door. *)
let ride_into_academy_plan = "ride_into_academy.plan.json"

let bus_stop_to_mossui_plan =
  Filename.concat plan_dir "02.11-bus-stop-to-mossui.plan.json"

(* academy_entrance: 02.15-academy-entrance's Violet pass (en, 2026-12-05,
   testing-27: along the bridge into the entrance plaza, the welcome double
   battle with a refused move and a send-in by the party's HP bars, the talk
   after it). Its refused move was a false one: the partner's action menu read
   as the move menu on slot 1 and B took the lead's move back. The battle reads
   that menu as the partner's, so the replay matches up to that B (wire log line
   4817) and diverges there; the send-in and the talk after it go unreplayed
   until the entrance is recorded again. Its save then failed (the menu cursor
   had been left on Options by hand), so the log is cut where that save began
   and ends with a synthetic unsubscribe and shutdown. Scarlet's passes were
   recorded before the HP-bar send-in, whose probes the battle subscribes.
   terarium: 02.16-terarium's
   Scarlet pass (zh-Hant, 2026-12-05, testing-8: through the ticket gates, the
   destination panel, down the tunnel, Lacey's tour, the end saved); the 300 ms
   wait that ends each of its two mashes is added to it by hand, answered at
   once, and the ids after it are moved up to fit. back_to_cortondo: 02.17-back-to-cortondo's
   Violet pass (English, 2026-12-06, testing-2: the fly from the Terarium's
   overlook to Cortondo West Pokécenter across the Blueberry-to-Paldea map
   switch, the end saved). *)
let academy_entrance_plan =
  Filename.concat plan_dir "02.15-academy-entrance.plan.json"

let terarium_plan = Filename.concat plan_dir "02.16-terarium.plan.json"

let back_to_cortondo_plan =
  Filename.concat plan_dir "02.17-back-to-cortondo.plan.json"

let nemona_battle_plan =
  Filename.concat plan_dir "01.04-nemona-battle.plan.json"

(* The events before the one named [before_event] (all with none): a plan's
   events added after its wire log was recorded, which the next fresh
   playthrough covers. *)
let up_to_event before_event events =
  let open Yojson.Safe.Util in
  match before_event with
  | None -> events
  | Some id ->
      let rec take = function
        | [] -> assert_failure ("no event " ^ id ^ " in the plan")
        | event :: _ when to_string (member "id" event) = id -> []
        | event :: rest -> event :: take rest
      in
      take events

(* These recordings include opening the menu at checkpoint end. Replay that
   ending against the original wire requests while keeping the route in sync
   with the shipped plan. The Mossui recording exercises ensure_overworld. *)
let with_recorded_menu ?before_event plan run =
  let open Yojson.Safe.Util in
  let plan = Yojson.Safe.from_file plan in
  let checkpoint = member "checkpoint" plan in
  let events =
    up_to_event before_event (to_list (member "events" checkpoint))
  in
  let ending, earlier =
    match List.rev events with
    | last :: rest -> (Some (to_string (member "kind" last)), rest)
    | [] -> (None, [])
  in
  assert_that ending (is_some_and (equal_to ~printer:Fun.id "ensure_overworld"));
  let menu =
    `Assoc [ ("id", `String "open_menu"); ("kind", `String "open_menu") ]
  in
  let recorded_events = List.rev (menu :: earlier) in
  let patch record key value =
    `Assoc
      (List.map
         (fun (field, old) -> (field, if field = key then value else old))
         (to_assoc record))
  in
  let checkpoint = patch checkpoint "events" (`List recorded_events) in
  let path = Filename.temp_file "sv-recorded-menu-" ".plan.json" in
  Fun.protect
    ~finally:(fun () -> Sys.remove path)
    (fun () ->
      Yojson.Safe.to_file path (patch plan "checkpoint" checkpoint);
      run path)

(* The main menu's party-card probes (Sv_readers.Main_menu), which every
   recording made before they were read lacks: those replays allow exactly
   these as new, and they read missing. *)
let party_card_ids =
  [
    "sv.main_menu_party0_name";
    "sv.main_menu_party0_corner";
    "sv.main_menu_party0_letters";
    "sv.main_menu_party0_bar";
    "sv.main_menu_party1_name";
    "sv.main_menu_party1_corner";
    "sv.main_menu_party1_letters";
    "sv.main_menu_party1_bar";
    "sv.main_menu_party2_name";
    "sv.main_menu_party2_corner";
    "sv.main_menu_party2_letters";
    "sv.main_menu_party2_bar";
    "sv.main_menu_party3_name";
    "sv.main_menu_party3_corner";
    "sv.main_menu_party3_letters";
    "sv.main_menu_party3_bar";
    "sv.main_menu_party4_name";
    "sv.main_menu_party4_corner";
    "sv.main_menu_party4_letters";
    "sv.main_menu_party4_bar";
    "sv.main_menu_party5_name";
    "sv.main_menu_party5_corner";
    "sv.main_menu_party5_letters";
    "sv.main_menu_party5_bar";
  ]

let party_cards = Replay.Allowed party_card_ids

(* The dialogs a start from HOME reads since the log was recorded
   (Switch.Start_screens: the online check, a system error and HOME's question
   to close another game). *)
let start_dialog_ids =
  [
    "check_online.box_top";
    "check_online.box_mid";
    "check_online.top";
    "check_online.left";
    "check_online.bottom_solid";
    "check_online.bottom_buttons";
    "system_error.close_edge";
    "system_error.details_edge";
    "system_error.top";
    "system_error.bottom";
    "close_game.top";
    "close_game.left";
    "close_game.text_row";
  ]

let replay_matching ?(reload = false) ?(save_end = false) ?(check_game = false)
    ?new_probes ?new_templates ?(plan = plan) ?(options = [])
    ?(recorded_menu = false) ?before_event log ~expect =
  let run path =
    assert_that
      (Runs.replay ~reload ~save_end ~check_game ?new_probes ?new_templates log
         path options)
      expect
  in
  if recorded_menu then with_recorded_menu ?before_event plan run else run plan

let replay ?reload ?save_end ?check_game ?new_probes ?new_templates ?plan
    ?options ?recorded_menu ?before_event log code _ =
  replay_matching ?reload ?save_end ?check_game ?new_probes ?new_templates ?plan
    ?options ?recorded_menu ?before_event log
    ~expect:(is_ok_and_holds (equal_to ~printer:string_of_int code))

(* The recorded fine push a sized one replaces. *)
let recorded_fine_push = [ "log has submit"; "hold 64 cooldown 800]" ]

(* A recording from before camera turns sized each push by the last one's
   turn ({!Sv_walk.Camera_turn}): it replays up to where the first sized turn
   leaves the log, at wire log line [line], where the log has the fine 64 ms
   push the sized one replaces. *)
let replay_to_sized_turn ?save_end ?new_probes ?new_templates ?plan ?options
    ?recorded_menu log ~line _ =
  replay_matching ?save_end ?new_probes ?new_templates ?plan ?options
    ?recorded_menu log
    ~expect:
      (is_error_and_holds
         (all_of
            (contains_substring (Printf.sprintf "wire log line %d:" line)
            :: List.map contains_substring recorded_fine_push)))

(* A recording from before a walk to a dialog box held the stick in one go
   ({!Sv_walk.Story_walk.until_dialog}): it replays up to that walk, at wire
   log line [line], where the log has the first of its 500 ms steps at
   [stick]. *)
let replay_to_held_walk ?plan log ~line ~stick _ =
  replay_matching ?plan log
    ~expect:
      (is_error_and_holds
         (all_of
            [
              contains_substring (Printf.sprintf "wire log line %d:" line);
              contains_substring "log has submit";
              contains_substring
                (Printf.sprintf "[press  left %s hold 500 cooldown 160]" stick);
            ]))

(* A recording from before the save left the menu one read B at a time
   ({!Sv_actions.Tutorial_save.run_to_overworld}): it replays up to the save's
   way out, at wire log line [line], where the log has the 1600 ms B mash that
   went on into the overworld. *)
let replay_to_save_exit ?save_end ?new_probes ?plan ?options ?recorded_menu
    ?before_event log ~line _ =
  replay_matching ?save_end ?new_probes ?plan ?options ?recorded_menu
    ?before_event log
    ~expect:
      (is_error_and_holds
         (all_of
            [
              contains_substring (Printf.sprintf "wire log line %d:" line);
              contains_substring "log has submit";
              contains_substring
                (String.concat "; "
                   (List.init 8 (fun _ -> "press B hold 80 cooldown 120"))
                ^ "]");
            ]))

(* A recording from before held walks pointed the left stick off the camera
   ({!Sv_walk.Camera_stick}): it replays up to the first held move at wire log
   line [line], where the log has the camera turn (or straight-up hold) that
   the angled left-stick hold replaces. *)
let replay_to_camera_stick ?reload ?save_end ?new_probes ?new_templates ?plan
    ?options ?recorded_menu ?(was = "right ") log ~line _ =
  replay_matching ?reload ?save_end ?new_probes ?new_templates ?plan ?options
    ?recorded_menu log
    ~expect:
      (is_error_and_holds
         (all_of
            [
              contains_substring (Printf.sprintf "wire log line %d:" line);
              contains_substring "log has submit";
              contains_substring was;
            ]))

let save_exit_at_menu = replay_to_save_exit ~recorded_menu:true
let sized_turn_at_menu = replay_to_sized_turn ~recorded_menu:true
let camera_stick_at_menu = replay_to_camera_stick ~recorded_menu:true

(* A recording from before walks fought wild battles, when they fled at once:
   it replays up to that battle, and stops where the recorded flee pressed Up
   at wire log line [line]. *)
let replay_to_wild_battle ?(options = []) ?new_probes ~plan log ~line _ =
  with_recorded_menu plan (fun path ->
      assert_that
        (Runs.replay ~save_end:true ?new_probes log path options)
        (is_error_and_holds
           (all_of
              [
                contains_substring (Printf.sprintf "wire log line %d:" line);
                contains_substring "log has submit";
                contains_substring "[press Up hold 160 cooldown 840]";
              ])))

(* A recording from before a travel change read the main menu's ride row: it
   replays up to the first Plus, at wire log line [line], where X now opens
   the menu instead. *)
let replay_to_ride_read ?(reload = false) ?(recorded_menu = false)
    ?(options = []) ?new_probes ~plan log ~line _ =
  let run path =
    assert_that
      (Runs.replay ~reload ?new_probes log path options)
      (is_error_and_holds
         (all_of
            [
              contains_substring (Printf.sprintf "wire log line %d:" line);
              contains_substring "log has submit";
              contains_substring "[press Plus hold 160 cooldown 1500]";
            ]))
  in
  if recorded_menu then with_recorded_menu plan run else run plan

(* A recording from before the battle's heal rules read the Bag on screen: it
   replays up to the battle's subscribe (id [subscribe_id]) at wire log line
   [line], which now adds the Bag's probes. *)
let replay_to_heal_read ?new_probes ~plan log ~line ~subscribe_id _ =
  with_recorded_menu plan (fun path ->
      assert_that
        (Runs.replay ?new_probes log path [])
        (is_error_and_holds
           (all_of
              [
                contains_substring (Printf.sprintf "wire log line %d:" line);
                contains_substring
                  (Printf.sprintf "log has subscribe (id %d)" subscribe_id);
              ])))

(* A recording from before a trainer battle looked for the wild ball button
   (Trainer_battle's [wild_template]) replays with the button's template
   upload and probe allowed: the probe reads missing, so no battle is wild. *)
let with_wild_check run =
  let template = Sv_readers.Wild_ball_button.template in
  match Repo_io.Repo_files.read_bytes template with
  | Error e -> assert_failure e
  | Ok png ->
      run
        ~new_probes:(Replay.Allowed ("sv.wild_ball_button" :: party_card_ids))
        ~new_templates:[ ({ name = template; png } : Replay.new_template) ]

(* {!with_wild_check}'s replay up to the first sized camera turn. *)
let sized_turn_with_wild_check ?options ~plan log ~line ctx =
  with_wild_check (fun ~new_probes ~new_templates ->
      replay_to_sized_turn ?options ~plan ~new_probes ~new_templates log ~line
        ctx)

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
       "SV opening precedes the first save: verification, multiple runs, and \
        retries require a saved checkpoint")
    result

(* A language with no game-text templates is refused for a checkpoint that
   reads the game's text, before the wire log is replayed. *)
let unread_language_refused _ =
  match Runs.replay "settings.wire.jsonl" settings_plan [ "language=fr" ] with
  | Ok code -> assert_failure (Printf.sprintf "replayed (%d), not refused" code)
  | Error message ->
      assert_equal ~printer:Fun.id
        "--options language=fr: the checkpoints after 00.00-new-game read the \
         game's text, and only en and zh-Hant have their templates yet; run \
         00.00-new-game alone in fr"
        message

(* The new game alone reads no game text: any language on its list starts it.
   The recorded zh-Hant pass then diverges at the language label's template,
   which shows the run got past its inputs. *)
let new_game_any_language _ =
  match
    Runs.replay "new_game.wire.jsonl" new_game_plan
      [ "game=scarlet"; "language=fr"; "look=7" ]
  with
  | Ok code ->
      assert_failure (Printf.sprintf "replayed (%d), not diverged" code)
  | Error message ->
      assert_bool message (String.starts_with ~prefix:"replay diverged" message)

(* A log recorded before the fly read the menu at the map's cursor: the run
   matches it up to the fly's subscribe (id 8), which now adds the menu's
   probes. *)
let diverges_at_fly ?(options = [ "language=zh-Hant" ]) ?(check_game = false)
    ?(subscribe_id = 8) ?new_probes ~plan log _ =
  assert_that
    (Runs.replay ~check_game ?new_probes log plan options)
    (is_error_and_holds
       (all_of
          [
            contains_substring "replay diverged";
            contains_substring
              (Printf.sprintf "log has subscribe (id %d)" subscribe_id);
          ]))

(* Recorded while Home_tile read HOME's title (a Traditional Chinese glyph):
   it reads the tile's art now, so the replay stops at the first template
   upload, the art's where the log has the title's. A new console recording
   brings each back to a full replay. *)
let diverges_at_home_art ?(options = []) ?(check_game = false) ~plan log _ =
  assert_that
    (Runs.replay ~check_game log plan options)
    (is_error_and_holds
       (all_of
          [
            contains_substring "replay diverged";
            contains_substring "template differs";
          ]))

let () =
  run_test_tt_main
    ("SV opening series"
    >::: [
           "recorded new game: diverges at HOME's tile art"
           >:: diverges_at_home_art ~plan:new_game_plan
                 ~options:[ "game=scarlet"; "language=zh-Hant"; "look=7" ]
                 "new_game.wire.jsonl";
           "recorded settings"
           >:: replay ~plan:settings_plan "settings.wire.jsonl" 0;
           "recorded map tutorial (up to its first walk to a dialog box)"
           >:: replay_to_held_walk ~plan:map_tutorial_plan
                 "map_tutorial.wire.jsonl" ~line:1096 ~stick:"-1,0";
           "recorded pick starter (up to its first sized camera turn)"
           >:: replay_to_sized_turn ~new_probes:party_cards
                 ~plan:pick_starter_plan "pick_starter.wire.jsonl" ~line:612;
           "recorded Nemona battle (up to its save's way out)"
           >:: save_exit_at_menu ~new_probes:party_cards
                 ~plan:nemona_battle_plan "nemona_battle.wire.jsonl" ~line:528;
           "recorded Mom's sandwich (up to its save's way out)"
           >:: save_exit_at_menu ~new_probes:party_cards ~plan:mom_sandwich_plan
                 "mom_sandwich.wire.jsonl" ~line:528;
           "recorded mystery cry (up to its wild-battle flee)"
           >:: replay_to_wild_battle ~new_probes:party_cards
                 ~plan:mystery_cry_plan ~options:[ "language=en" ]
                 "mystery_cry.wire.jsonl" ~line:38;
           "recorded rescue legendary (up to its first camera-relative hold)"
           >:: camera_stick_at_menu ~new_probes:party_cards
                 ~plan:rescue_legendary_plan "rescue_legendary.wire.jsonl"
                 ~line:25;
           "recorded Arven battle (up to its first camera-relative hold)"
           (* Its log ends where its save began: that save waited 22 s for a
              menu the reader now sees at once (Menu_highlight's spread), so
              the rest no longer matched. The other recordings keep the save. *)
           >:: camera_stick_at_menu ~new_probes:party_cards
                 ~plan:arven_battle_plan ~was:"left 0,1 "
                 "arven_battle.wire.jsonl" ~line:25;
           "recorded Lighthouse Nemona (up to its first sized camera turn)"
           >:: sized_turn_at_menu ~new_probes:party_cards
                 ~plan:lighthouse_nemona_plan "lighthouse_nemona.wire.jsonl"
                 ~line:48;
           "recorded Los Platos (up to its first sized camera turn)"
           >:: sized_turn_at_menu ~new_probes:party_cards ~save_end:true
                 ~plan:los_platos_plan "los_platos.wire.jsonl" ~line:56;
           "recorded Mesagoza South (up to its first camera-relative hold)"
           >:: camera_stick_at_menu ~new_probes:party_cards ~save_end:true
                 ~plan:mesagoza_south_plan "mesagoza_south.wire.jsonl" ~line:25;
           "recorded Nemona Mesagoza (up to its first camera-relative hold)"
           >:: camera_stick_at_menu ~new_probes:party_cards ~save_end:true
                 ~plan:nemona_mesagoza_plan "nemona_mesagoza.wire.jsonl"
                 ~line:25;
           "recorded Team Star (up to its first camera-relative hold)"
           >:: camera_stick_at_menu ~new_probes:party_cards ~save_end:true
                 ~plan:team_star_plan "team_star.wire.jsonl" ~line:25;
           "recorded Jacq classroom (up to its first sized camera turn)"
           >:: sized_turn_at_menu ~new_probes:party_cards ~save_end:true
                 ~plan:jacq_classroom_plan "jacq_classroom.wire.jsonl" ~line:109;
           "recorded Arven cafeteria (up to its save's way out)"
           >:: save_exit_at_menu ~new_probes:party_cards ~save_end:true
                 ~plan:arven_cafeteria_plan "arven_cafeteria.wire.jsonl"
                 ~line:3184;
           "recorded Staff room (up to its save's way out)"
           >:: save_exit_at_menu ~new_probes:party_cards ~save_end:true
                 ~plan:staff_room_plan "staff_room.wire.jsonl" ~line:7029;
           "recorded Director's office (up to its save's way out)"
           >:: save_exit_at_menu ~new_probes:party_cards ~save_end:true
                 ~plan:directors_office_plan "directors_office.wire.jsonl"
                 ~line:4613;
           "recorded Dorm (up to its save's way out)"
           >:: save_exit_at_menu ~new_probes:party_cards ~save_end:true
                 ~plan:dorm_plan "dorm.wire.jsonl" ~line:4722;
           (* Recorded before get_off_ride: its log ends riding, and the saves
              are past it, so the dismount is covered at the next fresh
              playthrough. *)
           "recorded Treasure Hunt (up to its save's way out)"
           >:: save_exit_at_menu ~new_probes:party_cards ~save_end:true
                 ~plan:treasure_hunt_plan ~before_event:"get_off_ride"
                 "treasure_hunt.wire.jsonl" ~line:8263;
           "recorded Mesagoza West Gate (up to its first camera-relative hold)"
           >:: camera_stick_at_menu ~new_probes:party_cards ~save_end:true
                 ~plan:mesagoza_west_gate_plan "mesagoza_west_gate.wire.jsonl"
                 ~line:25;
           "recorded South Province Area Two (up to its mount)"
           >:: replay_to_ride_read ~new_probes:party_cards ~recorded_menu:true
                 ~plan:south_province_area_two_plan
                 "south_province_area_two.wire.jsonl" ~line:17;
           "recorded Cortondo East (up to its mount)"
           >:: replay_to_ride_read ~new_probes:party_cards ~recorded_menu:true
                 ~plan:cortondo_east_plan "cortondo_east.wire.jsonl" ~line:17;
           "recorded Cortondo Gym reception (register and walk to West \
            Pokécenter) (up to its first camera-relative hold)"
           >:: camera_stick_at_menu ~new_probes:party_cards ~save_end:true
                 ~plan:cortondo_gym_reception_plan
                 "cortondo_gym_reception.wire.jsonl" ~line:32;
           "recorded Olive Roll Trainer 1 (up to its mount)"
           >:: replay_to_ride_read ~new_probes:party_cards
                 ~plan:olive_roll_trainer_1_plan ~options:[ "language=en" ]
                 "olive_roll_trainer_1.wire.jsonl" ~line:17;
           "a checkpoint past the new game takes the run's game (its check \
            runs live, before a first attempt, not in a replay)"
           >:: replay_to_ride_read ~new_probes:party_cards
                 ~plan:olive_roll_trainer_1_plan
                 ~options:[ "language=en"; "game=violet" ]
                 "olive_roll_trainer_1.wire.jsonl" ~line:17;
           "recorded Olive Roll Trainer 2 (Disable rotation, send-in, Auto \
            Heal) (up to its first sized camera turn)"
           >:: sized_turn_with_wild_check ~plan:olive_roll_trainer_2_plan
                 ~options:[ "language=zh-Hant" ]
                 "olive_roll_trainer_2.wire.jsonl" ~line:2464;
           "recorded Cortondo Gym entry (Pokecenter heal, up to its first \
            camera-relative hold)"
           >:: camera_stick_at_menu
                 ~new_probes:
                   (Replay.Allowed (party_card_ids @ start_dialog_ids))
                 ~reload:true ~plan:cortondo_gym_entry_plan
                 "cortondo_gym_entry.wire.jsonl" ~line:2590;
           "recorded Cortondo Gym battle (up to its heal's Bag read)"
           >:: replay_to_heal_read ~new_probes:party_cards
                 ~plan:cortondo_gym_battle_plan "cortondo_gym_battle.wire.jsonl"
                 ~line:2116 ~subscribe_id:11;
           "recorded Kitakami bus stop to Mossui Town (up to its first \
            camera-relative hold)"
           >:: replay_to_camera_stick ~new_probes:party_cards
                 ~plan:bus_stop_to_mossui_plan "bus_stop_to_mossui.wire.jsonl"
                 ~line:25;
           "recorded Blueberry Academy entrance (up to its first sized camera \
            turn)"
           >:: sized_turn_with_wild_check ~plan:academy_entrance_plan
                 "academy_entrance.wire.jsonl" ~line:49;
           "recorded Terarium (ticket gates, tunnel, Lacey's tour, up to its \
            save's way out)"
           >:: replay_to_save_exit ~new_probes:party_cards ~save_end:true
                 ~plan:terarium_plan ~options:[ "language=zh-Hant" ]
                 "terarium.wire.jsonl" ~line:5563;
           "fly from Blueberry to the academy: diverges at the menu's probes"
           >:: diverges_at_fly ~new_probes:party_cards
                 ~plan:fly_blueberry_to_academy_plan
                 "fly_blueberry_to_academy.wire.jsonl";
           "a walk by ride after a fly: diverges at the menu's probes"
           >:: diverges_at_fly ~new_probes:party_cards
                 ~plan:ride_into_academy_plan "ride_into_academy.wire.jsonl";
           "fly back to Cortondo West: diverges at HOME's tile art"
           >:: diverges_at_home_art ~plan:back_to_cortondo_plan ~check_game:true
                 ~options:[ "language=en"; "game=violet" ]
                 "back_to_cortondo.wire.jsonl";
           "recorded pass" >:: replay "opening.wire.jsonl" 0;
           "recorded lost stand" >:: replay "still_seated.wire.jsonl" 1;
           "pre-save repeat refused before backend setup" >:: no_repeat;
           "language without game-text templates refused"
           >:: unread_language_refused;
           "new game alone in any language" >:: new_game_any_language;
         ])

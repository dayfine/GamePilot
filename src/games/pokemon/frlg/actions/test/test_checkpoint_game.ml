(* FireRed's Game.t through the story runner: a route out of the player's
   house, then a talk, on a scripted screen; a route with no position to walk
   from; and the plan's one-tile step. *)

open Frlg_actions
open Frlg_overworld_fixtures
module S = Scripted_screen

let event id kind : Pokemon_engine.Plan.event =
  {
    id;
    kind;
    way = None;
    why = id;
    skip_if = [];
    declared_after = None;
    once_per_save = false;
  }

let pallet_door : Pokemon_engine.Pose.grid =
  { map = "PalletTown"; tiles = [ { x = 6; y = 8 } ]; facing = None }

let checkpoint : Pokemon_engine.Plan.checkpoint =
  {
    checkpoint_id = "test";
    title = "out and talk";
    start = None;
    events =
      [
        event "out"
          (Game
             (Route
                {
                  target = pallet_door;
                  fight_wild = false;
                  fight_trainers = false;
                }));
        event "talk" Talk;
      ];
  }

(* A hold's warp fades; an A shows text for a second. *)
let react screen (p : S.press) =
  if S.holds_dpad p && p.hold_ms > 160 then (
    S.show screen ~at_ms:(p.at_ms + p.hold_ms + 50) S.Black;
    S.show screen ~at_ms:(p.at_ms + p.hold_ms + 450) S.Overworld);
  if p.buttons = [ Wire.A ] then (
    S.show screen ~at_ms:(p.at_ms + 200) S.Dialog;
    S.show screen ~at_ms:(p.at_ms + 1200) S.Overworld)

let config ?console_id ?(fly_user_memory = Fly_user_memory.create ()) ~world
    ~party () : Checkpoint_game.config =
  {
    world;
    gait = Walking;
    flee = ignore;
    flags = (fun _ -> false);
    party = Some (Party_roster.of_list party);
    grind_cap = None;
    center = None;
    reload = (fun () -> Ok ());
    program_options = Run_options.none;
    default_frame_model = Wild_rng_plan.default_frame_model;
    rng_reset_mode = Rng_reset.Mgba;
    console_id;
    fly_user_memory;
    log = ignore;
  }

let run ?(world = Frlg_world.pallet) ?(react = react) ?(checkpoint = checkpoint)
    ?(party = []) ?console_id start () =
  let screen = S.create ~react () in
  let t = Checkpoint_game.create (config ?console_id ~world ~party ()) ~start in
  let result =
    S.run screen (fun () ->
        Pokemon_engine.Runner.run (Checkpoint_game.game t) checkpoint)
  in
  let outcome =
    match result with
    | Ok () -> "ok"
    | Error f -> Pokemon_engine.Failure.to_string f
  in
  let at =
    Option.fold ~none:"unknown" ~some:Pokemon_engine.Pose.observed_to_string
      ((Checkpoint_game.game t).position ())
  in
  Printf.sprintf "%s; at %s; %s" outcome at (S.presses_text screen)

let house : Pokemon_engine.Pose.observed =
  {
    at_map = "PalletTown_PlayersHouse_1F";
    at_tile = { x = 4; y = 6 };
    faces = None;
  }

let swap_event species : Pokemon_engine.Plan.event =
  {
    (event "swap"
       (Named_action [ ("species", `String species); ("target_slot", `Int 1) ]))
    with
    way = Some "party_swap";
  }

(* A static RNG on the Switch's frame model: its calibration is the run's
   console's. *)
let switch_static_rng : Pokemon_engine.Plan.event =
  {
    (event "rng"
       (Named_action
          [
            ("species", `String "zapdos");
            ("seeds", `String "rng_seeds_mgba_sevii_save.json");
            ("advances", `List [ `Int 900; `Int 4000 ]);
            ("tid", `Int 1);
            ("sid", `Int 2);
            ("frame_model", `String "switch");
          ]))
    with
    way = Some "static_rng";
  }

let swap_checkpoint species =
  { checkpoint with events = [ swap_event species ] }

(* A trade that ran before this save passes without a press; its declared
   tile is where the player is taken to stand, as for a built-in event. *)
let done_trade : Pokemon_engine.Plan.event =
  {
    (event "trade"
       (Named_action
          [ ("species", `String "spearow"); ("receive", `String "farfetchd") ]))
    with
    way = Some "ingame_trade";
    declared_after =
      Some
        (Grid
           {
             map = "PalletTown_PlayersHouse_1F";
             tiles = [ { x = 3; y = 5 } ];
             facing = Some North;
           });
  }

(* The trade declared on the tile the player stands on, with no facing: the
   facing reckoned before it stays (mg-04 testing run 9: Fly's landing facing
   south was lost to its declared tile, and the walk after it led with a turn
   tap). *)
let done_trade_no_facing : Pokemon_engine.Plan.event =
  {
    done_trade with
    declared_after =
      Some
        (Grid
           {
             map = "PalletTown_PlayersHouse_1F";
             tiles = [ { x = 4; y = 6 } ];
             facing = None;
           });
  }

(* mg-02's Cut, then its walk north through the tree's tile to the grass. *)
let cut_then_grass : Pokemon_engine.Plan.checkpoint =
  {
    checkpoint_id = "test";
    title = "cut and on";
    start = None;
    events =
      [
        {
          (event "cut" (Named_action [ ("direction", `String "north") ])) with
          way = Some "cut_tree";
        };
        event "grass"
          (Game
             (Route
                {
                  target =
                    {
                      map = "Route16";
                      tiles = [ { x = 35; y = 6 } ];
                      facing = Some East;
                    };
                  fight_wild = false;
                  fight_trainers = false;
                }));
      ];
  }

(* A on the tree asks; YES fells it. *)
let cut_screen screen (p : S.press) =
  let show d s = S.show screen ~at_ms:(p.at_ms + d) s in
  if p.buttons = [ Wire.A ] then
    match S.screen_at screen p.at_ms with
    | S.Overworld -> show 200 S.Question
    | S.Question ->
        show 100 S.Dialog;
        show 1600 S.Overworld
    | _ -> ()

let below_tree : Pokemon_engine.Pose.observed =
  { at_map = "Route16"; at_tile = { x = 41; y = 12 }; faces = Some North }

(* The plan's [step]: one tile, nothing watched, as onto a scene's tile. *)
let step_checkpoint direction =
  { checkpoint with events = [ event "step" (Game (Step direction)) ] }

(* A cut_tree whose handler passed, given these arguments: the tree cut, or
   the event's failure. Nothing is pressed (the handler is a stub). *)
let cut_with args =
  let t =
    Checkpoint_state.create
      (config ~world:Frlg_world.pallet ~party:[] ())
      ~start:(Some below_tree)
  in
  let _, cut = Checkpoint_trees.cutting t ("cut_tree", fun _ _ -> Ok ()) in
  cut (event "cut" (Named_action args)) args

(* The cut's result is the expected failure, its [repeats] included. *)
let check_cut name args (expected : Pokemon_engine.Failure.cause) =
  Table_test.report name
    (match cut_with args with
    | Error cause when cause = expected -> Ok ()
    | Error cause ->
        Error
          (Printf.sprintf "%s (repeats %b)"
             (Pokemon_engine.Failure.cause_to_string cause)
             cause.repeats)
    | Ok () -> Error "the cut passed")

let in_pallet faces : Pokemon_engine.Pose.observed =
  { at_map = "PalletTown"; at_tile = { x = 12; y = 9 }; faces }

let case name input expectation = { Table_test.name; input; expectation }

(* The Fly user remembered (slot 4) before the checkpoint runs on the
   scripted screen: whether it is still remembered after. *)
let kept_through ?(party = []) checkpoint start () =
  let fly_user_memory = Fly_user_memory.create () in
  Fly_user_memory.remember fly_user_memory { slot = 4; menu_row = 2 };
  let t =
    Checkpoint_game.create
      (config ~fly_user_memory ~world:Frlg_world.pallet ~party ())
      ~start
  in
  let screen = S.create ~react () in
  ignore
    (S.run screen (fun () ->
         Pokemon_engine.Runner.run (Checkpoint_game.game t) checkpoint)
      : (unit, Pokemon_engine.Failure.t) result);
  string_of_bool (Option.is_some (Fly_user_memory.find fly_user_memory))

(* Fly_user_memory on its own: slot 4 remembered (and saved, when
   [in_save]), then [steps]; whether it is still remembered, and the lines
   logged. *)
let memory_after ?(in_save = false) steps =
  let memory = Fly_user_memory.create () in
  Fly_user_memory.remember memory { slot = 4; menu_row = 2 };
  if in_save then Fly_user_memory.saved memory;
  let lines = ref [] in
  List.iter (fun step -> step ~log:(fun l -> lines := l :: !lines) memory) steps;
  (Option.is_some (Fly_user_memory.find memory), List.rev !lines)

let kept steps () = string_of_bool (fst (memory_after steps))
let logged steps () = String.concat "\n" (snd (memory_after steps))

let action ?(passed = true) name ~log memory =
  Fly_user_memory.after_action ~log memory name ~passed

let left slots ~log memory = Fly_user_memory.members_left ~log memory slots

let saved_then steps ~log memory =
  Fly_user_memory.saved memory;
  List.iter (fun step -> step ~log memory) steps

let fly_user_memory_cases =
  [
    case "a Fly keeps it" (kept [ action "fly" ]) "true";
    case "a capture that passed keeps it: the catch joins after the last"
      (kept [ action "capture" ])
      "true";
    case "a capture that failed forgets it"
      (kept [ action ~passed:false "capture" ])
      "false";
    case
      "a wild RNG catch goes back to the save: a member found since, forgotten"
      (kept [ action "wild_rng" ])
      "false";
    case "a wild RNG catch after a save keeps it"
      (kept [ action "save_game"; action "wild_rng" ])
      "true";
    case "a failed save saves nothing"
      (kept [ action ~passed:false "save_game"; action "wild_rng" ])
      "false";
    case "a swap forgets it, saved or not"
      (kept [ saved_then [ action "party_swap" ] ])
      "false";
    case "a swap's line"
      (logged [ action "party_swap" ])
      "Fly: forgot slot 4 (after party_swap).";
    case "an action not listed forgets it"
      (kept [ action "new_action" ])
      "false";
    case "a deposit after the user keeps it" (kept [ left (Some [ 6 ]) ]) "true";
    case "a deposit of the user forgets it"
      (kept [ left (Some [ 4; 6 ]) ])
      "false";
    case "a deposit before the user forgets it"
      (kept [ left (Some [ 2 ]) ])
      "false";
    case "a deposit's line names the first slot that left"
      (logged [ left (Some [ 6; 2 ]) ])
      "Fly: forgot slot 4 (slot 2 left the party).";
    case "a deposit of slots unknown forgets it" (kept [ left None ]) "false";
    case "a Fly keeps it silently" (logged [ action "fly" ]) "";
  ]

(* Every action the memory keeps or catches with is one the game runs, so a
   rename does not silently turn a kept action into a forgetting one. *)
let not_game_actions () =
  let t =
    Checkpoint_game.create
      (config ~world:Frlg_world.pallet ~party:[] ())
      ~start:None
  in
  let names = List.map fst (Checkpoint_game.game t).game_actions in
  String.concat ", "
    (List.filter
       (fun n -> not (List.mem n names))
       (Fly_user_memory.keeping_actions @ Fly_user_memory.catching_actions))

let () =
  Table_test.run "checkpoint_game fly user memory"
    [
      case "a walk and a talk keep the Fly user"
        (kept_through checkpoint (Some house))
        "true";
      case "a trade forgets it"
        (kept_through ~party:[ "farfetchd" ]
           { checkpoint with events = [ done_trade ] }
           (Some house))
        "false";
      case "a swap forgets it, even one that failed"
        (kept_through (swap_checkpoint "mr-mime") (Some house))
        "false";
      case "a trainer battle forgets it"
        (kept_through
           {
             checkpoint with
             events = [ event "fight" (Game (Battle { may_lose = false })) ];
           }
           (Some house))
        "false";
      case "every action the memory names is a game action" not_game_actions "";
    ];
  Table_test.run "fly user memory" fly_user_memory_cases

let () =
  check_cut "a cut_tree that passed with no direction fails as bad_args" []
    (Pokemon_engine.Failure.cause ~repeats:true "bad_args"
       "cut_tree: direction is missing.");
  check_cut "a cut_tree that passed with a bad direction fails as bad_args"
    [ ("direction", `String "up") ]
    (Pokemon_engine.Failure.cause ~repeats:true "bad_args"
       "cut_tree: direction \"up\" is not north, east, south or west.")

let () =
  Table_test.run "checkpoint_game"
    [
      case "a step: one tile on, facing its way"
        (run ~checkpoint:(step_checkpoint West) (Some (in_pallet (Some West))))
        "ok; at PalletTown (11, 9) west; left 267";
      case "a step facing another way: a turn tap first"
        (run ~checkpoint:(step_checkpoint West) (Some (in_pallet (Some South))))
        "ok; at PalletTown (11, 9) west; left, left 267";
      case
        "a step off the exit mat, through its warp, is refused, nothing pressed"
        (run ~checkpoint:(step_checkpoint South)
           (Some { house with at_tile = { x = 4; y = 8 }; faces = Some South }))
        "test event 1 (step): step_unsupported: the step south takes a warp or \
         may meet a wild battle; at PalletTown_PlayersHouse_1F (4, 8) south; ";
      case "a step with no position to step from"
        (run ~checkpoint:(step_checkpoint West) None)
        "test event 1 (step): position_unknown: no position to walk from; at \
         unknown; ";
      case "a route out of the house, then a talk" (run (Some house))
        "ok; at PalletTown (6, 8) south; down, down 667, A, B x6";
      case "no position to walk from" (run None)
        "test event 1 (out): position_unknown: no position to walk from; at \
         unknown; ";
      case "a Switch RNG action with no console fails, nothing pressed"
        (run
           ~checkpoint:{ checkpoint with events = [ switch_static_rng ] }
           (Some house))
        ("test event 1 (rng): no_console: " ^ Checkpoint_rng_actions.no_console
       ^ "; at PalletTown_PlayersHouse_1F (4, 6); ");
      case "a party swap of a species the party lacks presses nothing"
        (run ~checkpoint:(swap_checkpoint "mr-mime") (Some house))
        "test event 1 (swap): not_in_party: mr-mime is not in the party (); at \
         PalletTown_PlayersHouse_1F (4, 6); ";
      case "a game action that passed leaves the player on its declared tile"
        (run
           ~checkpoint:{ checkpoint with events = [ done_trade ] }
           ~party:[ "farfetchd" ] (Some house))
        "ok; at PalletTown_PlayersHouse_1F (3, 5) north; ";
      case
        "a declared tile with no facing, where the player stands, keeps the \
         facing"
        (run
           ~checkpoint:{ checkpoint with events = [ done_trade_no_facing ] }
           ~party:[ "farfetchd" ]
           (Some { house with faces = Some South }))
        "ok; at PalletTown_PlayersHouse_1F (4, 6) south; ";
      case
        "after a Cut the player stands on the tree's tile, and the walk on \
         goes through it"
        (run
           ~world:
             (Frlg_world.world ~edge_stalls:false [ "CeladonCity"; "Route16" ])
           ~react:cut_screen ~checkpoint:cut_then_grass (Some below_tree))
        "ok; at Route16 (35, 6) east; up, A x2, B x6, up, up 667, left, left \
         1468, up, up 400, right";
    ]

(* on_map:<map> answers from the reckoned position; other flags are the
   config's. *)
let on_map start flag =
  let t =
    Checkpoint_game.create (config ~world:Frlg_world.pallet ~party:[] ()) ~start
  in
  string_of_bool ((Checkpoint_game.game t).flag_holds flag)

let () =
  Table_test.run "checkpoint_game on_map"
    [
      case "on the map named: holds"
        (fun () -> on_map (Some below_tree) "on_map:Route16")
        "true";
      case "on another map: holds not"
        (fun () -> on_map (Some below_tree) "on_map:CeladonCity")
        "false";
      case "position unknown: holds not, the event runs"
        (fun () -> on_map None "on_map:Route16")
        "false";
      case "another flag: the config's"
        (fun () -> on_map (Some below_tree) "stocked")
        "false";
    ]

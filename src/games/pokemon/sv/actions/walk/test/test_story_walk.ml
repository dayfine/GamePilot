(* Sv_walk.Story_walk: continuous [Effects.race]-based [race_until_dialog]
   walks (forward default, custom stick direction, [Directional_spam_a], early
   exit when dialog is already shown, and timeout [walk_failed]).

   Fakes: [fake_game_steps] returns a scripted initial screen and records any
   [race] command batch sent without touching the daemon. *)

open OUnit2
open Matchers
module Ride_indicator = Sv_readers.Ride_indicator
module SW = Sv_walk.Story_walk

let fake_game_steps ~initial_dialog =
  let steps : SW.game_steps =
    {
      read_screen =
        (fun () -> { dialog = initial_dialog; overworld = not initial_dialog });
      submit =
        (fun _ -> assert_failure "race_until_dialog should not call submit");
      now = (fun () -> 0.);
      failed = (fun kind msg -> Engine_run.Failure.cause kind msg);
    }
  in
  steps

let test_already_in_dialog _ =
  let raced = ref false in
  let race _ ~stop:_ =
    raced := true;
    true
  in
  let res =
    SW.race_until_dialog ~race
      (fake_game_steps ~initial_dialog:true)
      Directional ~limit_ms:5_000
  in
  assert_that res (equal_to (Ok ()));
  assert_that !raced (equal_to false)

let test_directional_stops_on_dialog _ =
  let seen = ref [] in
  let race cs ~stop =
    seen := cs;
    assert_that (stop SW.{ dialog = false; overworld = true }) (equal_to false);
    assert_that (stop SW.{ dialog = true; overworld = false }) (equal_to true);
    true
  in
  let res =
    SW.race_until_dialog ~stick:(0., -1.) ~race
      (fake_game_steps ~initial_dialog:false)
      Directional ~limit_ms:10_000
  in
  assert_that res (equal_to (Ok ()));
  assert_that (List.length !seen) (equal_to ~printer:string_of_int 1)

let test_spam_a_and_timeout _ =
  let seen = ref [] in
  let race cs ~stop:_ =
    seen := cs;
    false
  in
  let res =
    SW.race_until_dialog ~race
      (fake_game_steps ~initial_dialog:false)
      Directional_spam_a ~limit_ms:1_600
  in
  assert_bool "multiple A-tap commands" (List.length !seen >= 20);
  match res with
  | Ok () -> assert_failure "expected walk_failed"
  | Error (c : Engine_run.Failure.cause) ->
      assert_that c.code (equal_to "walk_failed")

let test_enter_door_first_push _ =
  let submits = ref 0 in
  let steps : SW.game_steps =
    {
      read_screen = (fun () -> { dialog = false; overworld = true });
      submit = (fun _ -> incr submits);
      now = (fun () -> 0.);
      failed = (fun kind msg -> Engine_run.Failure.cause kind msg);
    }
  in
  let race _ ~stop =
    assert_that (stop SW.{ dialog = false; overworld = true }) (equal_to false);
    assert_that (stop SW.{ dialog = false; overworld = false }) (equal_to true);
    true
  in
  assert_that (SW.enter_door ~race steps) (equal_to (Ok ()));
  assert_that !submits (equal_to ~printer:string_of_int 0)

let test_enter_door_side_step_and_fail _ =
  let submits = ref 0 in
  let races = ref 0 in
  let steps : SW.game_steps =
    {
      read_screen = (fun () -> { dialog = false; overworld = true });
      submit = (fun _ -> incr submits);
      now = (fun () -> 0.);
      failed = (fun kind msg -> Engine_run.Failure.cause kind msg);
    }
  in
  let race_third _ ~stop:_ =
    incr races;
    !races = 3
  in
  assert_that (SW.enter_door ~race:race_third steps) (equal_to (Ok ()));
  assert_that !submits (equal_to ~printer:string_of_int 2);
  let res = SW.enter_door ~race:(fun _ ~stop:_ -> false) steps in
  match res with
  | Ok () -> assert_failure "expected door_failed"
  | Error (c : Engine_run.Failure.cause) ->
      assert_that c.code (equal_to "door_failed")

(* A talk probe pushes pressing A and stops at a dialog box; after a missed
   push it side-steps and pushes again, and fails with walk_failed. *)
let test_talk_probe_side_steps_and_fails _ =
  let submits = ref 0 in
  let races = ref 0 in
  let talking = ref false in
  let steps : SW.game_steps =
    {
      read_screen = (fun () -> { dialog = !talking; overworld = true });
      submit = (fun _ -> incr submits);
      now = (fun () -> 0.);
      failed = (fun kind msg -> Engine_run.Failure.cause kind msg);
    }
  in
  let presses_a cs =
    List.exists
      (function
        | Wire.Press { buttons; _ } -> List.mem Wire.A buttons
        | Wire.Wait _ -> false)
      cs
  in
  let race_second cs ~stop =
    incr races;
    assert_that (presses_a cs) (equal_to true);
    assert_that (stop SW.{ dialog = true; overworld = true }) (equal_to true);
    assert_that (stop SW.{ dialog = false; overworld = true }) (equal_to false);
    talking := !races = 2;
    !talking
  in
  assert_that (SW.talk_probe ~race:race_second steps) (equal_to (Ok ()));
  assert_that !submits (equal_to ~printer:string_of_int 1);
  talking := false;
  match SW.talk_probe ~race:(fun _ ~stop:_ -> false) steps with
  | Ok () -> assert_failure "expected walk_failed"
  | Error (c : Engine_run.Failure.cause) ->
      assert_that c.code (equal_to "walk_failed")

(* A wild battle that cuts into a talk probe stops it, and the probe fails with
   the battle on screen for the caller to fight. *)
let test_talk_probe_stops_at_a_battle _ =
  let battle = ref false in
  let steps : SW.game_steps =
    {
      read_screen = (fun () -> { dialog = false; overworld = not !battle });
      submit = ignore;
      now = (fun () -> 0.);
      failed = (fun kind msg -> Engine_run.Failure.cause kind msg);
    }
  in
  let race _ ~stop =
    battle := true;
    assert_that (stop SW.{ dialog = false; overworld = false }) (equal_to true);
    true
  in
  match SW.talk_probe ~race steps with
  | Ok () -> assert_failure "expected walk_failed"
  | Error (c : Engine_run.Failure.cause) ->
      assert_that c.code (equal_to "walk_failed")

(* The bell's box fades in: no minimap, no dialog yet, then the dialog. The
   probe waits for it and takes the talk. *)
let test_talk_probe_waits_for_the_box _ =
  let reads = ref 0 in
  let steps : SW.game_steps =
    {
      read_screen =
        (fun () ->
          incr reads;
          if !reads <= 1 then { dialog = false; overworld = true }
          else { dialog = !reads > 3; overworld = false });
      submit = ignore;
      now = (fun () -> 0.);
      failed = (fun kind msg -> Engine_run.Failure.cause kind msg);
    }
  in
  assert_that
    (SW.talk_probe ~race:(fun _ ~stop:_ -> true) steps)
    (equal_to (Ok ()))

(* [race], with an overworld that holds once it shows. *)
let then_holding race cs ~stop =
  match cs with [ Wire.Wait _ ] -> false | _ -> race cs ~stop

let test_mash_race_stops_on_overworld _ =
  let submits = ref 0 in
  let races = ref 0 in
  let seen = ref [] in
  let steps : SW.game_steps =
    {
      read_screen = (fun () -> { dialog = true; overworld = false });
      submit = (fun _ -> incr submits);
      now = (fun () -> 0.);
      failed = (fun kind msg -> Engine_run.Failure.cause kind msg);
    }
  in
  let race cs ~stop =
    incr races;
    seen := cs;
    assert_that (stop SW.{ dialog = true; overworld = false }) (equal_to false);
    assert_that (stop SW.{ dialog = true; overworld = true }) (equal_to false);
    assert_that (stop SW.{ dialog = false; overworld = false }) (equal_to false);
    assert_that (stop SW.{ dialog = false; overworld = true }) (equal_to true);
    true
  in
  let res =
    SW.mash_until_overworld ~race:(then_holding race) steps ~limit_ms:10_000
  in
  assert_that res (equal_to (Ok ()));
  assert_that !submits (equal_to ~printer:string_of_int 0);
  assert_that !races (equal_to ~printer:string_of_int 1);
  assert_that (List.length !seen > 0) (equal_to true)

let test_mash_race_skips_when_already_overworld _ =
  let submits = ref 0 in
  let races = ref 0 in
  let steps : SW.game_steps =
    {
      read_screen = (fun () -> { dialog = false; overworld = true });
      submit = (fun _ -> incr submits);
      now = (fun () -> 0.);
      failed = (fun kind msg -> Engine_run.Failure.cause kind msg);
    }
  in
  let race _ ~stop:_ =
    incr races;
    true
  in
  let res =
    SW.mash_until_overworld ~race:(then_holding race) steps ~limit_ms:10_000
  in
  assert_that res (equal_to (Ok ()));
  assert_that !submits (equal_to ~printer:string_of_int 0);
  assert_that !races (equal_to ~printer:string_of_int 0)

(* A scene shown picture by picture, one to a race: a mash stops where the
   overworld shows, a wait where it goes. *)
let overworld_in_a_scene ~first pictures =
  let left = ref pictures and now = ref first and sent = ref [] in
  let steps : SW.game_steps =
    {
      read_screen = (fun () -> !now);
      submit = (fun _ -> assert_failure "everything goes through the race");
      now = (fun () -> 0.);
      failed = (fun kind msg -> Engine_run.Failure.cause kind msg);
    }
  in
  let race cs ~stop =
    sent :=
      (match cs with [ Wire.Wait { wait_ms } ] -> `Wait wait_ms | _ -> `Mash)
      :: !sent;
    match !left with
    | [] -> assert_failure "raced past the scene's end"
    | next :: rest ->
        left := rest;
        now := next;
        stop next
  in
  let result = SW.mash_until_overworld ~race steps ~limit_ms:10_000 in
  (result, List.rev !sent)

let on_the_map = SW.{ dialog = false; overworld = true }
let in_a_scene = SW.{ dialog = false; overworld = false }
let in_a_box = SW.{ dialog = true; overworld = true }

(* As inside Research Station 4: the minimap for one frame between two boxes. *)
let test_mash_goes_on_after_a_flash_of_the_map _ =
  List.iter
    (fun after_the_flash ->
      assert_that
        (overworld_in_a_scene ~first:in_a_scene
           [ on_the_map; after_the_flash; on_the_map; on_the_map ])
        (equal_to (Ok (), [ `Mash; `Wait 300; `Mash; `Wait 300 ])))
    [ in_a_scene; in_a_box ]

let test_mash_begun_on_a_flash_of_the_map _ =
  assert_that
    (overworld_in_a_scene ~first:on_the_map
       [ in_a_scene; on_the_map; on_the_map ])
    (equal_to (Ok (), [ `Wait 300; `Mash; `Wait 300 ]))

let test_mash_race_timeout _ =
  let clock = ref 0. in
  let submits = ref 0 in
  let races = ref 0 in
  let steps : SW.game_steps =
    {
      read_screen = (fun () -> { dialog = false; overworld = false });
      submit = (fun _ -> incr submits);
      now = (fun () -> !clock);
      failed = (fun kind msg -> Engine_run.Failure.cause kind msg);
    }
  in
  let race _ ~stop:_ =
    incr races;
    clock := !clock +. 5_000.;
    false
  in
  let res =
    SW.mash_until_overworld ~race steps ~limit_ms:10_000
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  assert_that !submits (equal_to ~printer:string_of_int 0);
  assert_that !races (equal_to ~printer:string_of_int 2);
  assert_that res
    (is_error_and_holds (equal_to ~printer:Fun.id "overworld_failed"))

(* The timeout's message names the button mashed, and B after it. *)
let test_mash_timeout_names_button _ =
  let clock = ref 0. in
  let steps : SW.game_steps =
    {
      read_screen = (fun () -> { dialog = false; overworld = false });
      submit = (fun _ -> ());
      now = (fun () -> !clock);
      failed = (fun kind msg -> Engine_run.Failure.cause kind msg);
    }
  in
  let race _ ~stop:_ =
    clock := !clock +. 5_000.;
    false
  in
  let detail ~button ~b_after_a =
    clock := 0.;
    SW.mash_until_overworld ~button ~b_after_a ~race steps ~limit_ms:10_000
    |> Result.fold
         ~ok:(fun () -> "")
         ~error:(fun (c : Engine_run.Failure.cause) -> c.detail)
  in
  assert_that
    (detail ~button:Wire.B ~b_after_a:false)
    (equal_to ~printer:Fun.id "no overworld within 10 s of mashing B.");
  assert_that
    (detail ~button:Wire.A ~b_after_a:true)
    (equal_to ~printer:Fun.id "no overworld within 10 s of mashing A and B.")

(* [talk]: A pressed one at a time until the dialog box shows (here after the
   second), then the race mash, which stops on the overworld. *)
let test_talk_presses_a_until_dialog_then_races _ =
  let presses = ref [] in
  let races = ref 0 in
  let steps : SW.game_steps =
    {
      read_screen =
        (fun () ->
          let dialog = List.length !presses >= 2 in
          { dialog; overworld = not dialog });
      submit =
        (fun cs ->
          List.iter
            (function
              | Wire.Press { buttons; hold_ms; cooldown_ms; _ } ->
                  presses := (buttons, hold_ms, cooldown_ms) :: !presses
              | Wire.Wait _ -> assert_failure "talk must not wait")
            cs);
      now = (fun () -> 0.);
      failed = (fun kind msg -> Engine_run.Failure.cause kind msg);
    }
  in
  let race _ ~stop =
    incr races;
    assert_that (stop SW.{ dialog = true; overworld = true }) (equal_to false);
    assert_that (stop SW.{ dialog = false; overworld = true }) (equal_to true);
    true
  in
  assert_that
    (SW.talk ~race:(then_holding race) steps ~limit_ms:10_000)
    (equal_to (Ok ()));
  assert_that !presses
    (equal_to [ ([ Wire.A ], 160, 840); ([ Wire.A ], 160, 840) ]);
  assert_that !races (equal_to ~printer:string_of_int 1)

let test_talk_fails_without_a_dialog _ =
  let presses = ref 0 in
  let steps : SW.game_steps =
    {
      read_screen = (fun () -> { dialog = false; overworld = true });
      submit = (fun _ -> incr presses);
      now = (fun () -> 0.);
      failed = (fun kind msg -> Engine_run.Failure.cause kind msg);
    }
  in
  let race _ ~stop:_ = assert_failure "no mash without a dialog" in
  let res =
    SW.talk ~race steps ~limit_ms:10_000
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  assert_that res (is_error_and_holds (equal_to ~printer:Fun.id "talk_failed"));
  assert_that !presses (equal_to ~printer:string_of_int 5)

(* Level-up steps for walks that meet no wild battle: any read fails. *)
let unexpected_level_up =
  Sv_actions.Battle_level_up_steps.make
    ~read_screen:(fun () -> assert_failure "unexpected level-up read")
    ~submit:(fun _ -> assert_failure "unexpected level-up press")
    ~now:(fun () -> 0.)
    ~log:ignore

module WT = Sv_walk.Walk_and_talk

let fake_overworld_game_steps read_screen : WT.game_steps =
  let clock = ref 0. in
  let submit = function
    | [ Wire.Wait { wait_ms } ] -> clock := !clock +. float_of_int wait_ms
    | _ -> assert_failure "ensure_overworld must only wait"
  in
  {
    read_screen;
    read_position =
      (fun ~map:_ ~last:_ -> assert_failure "unexpected position read");
    (* No battle on screen: ensure_overworld's wait fails before it looks. *)
    read_battle_slot = (fun () -> None);
    read_map_position = (fun ~map:_ ~around:_ -> None);
    read_north_by_map = (fun () -> None);
    on_land = (fun ~map:_ _ -> None);
    read_move_slot = (fun () -> assert_failure "unexpected move read");
    read_next_pokemon_prompt =
      (fun () -> assert_failure "unexpected prompt read");
    level_up = unexpected_level_up;
    read_pokecenter_icons = (fun () -> assert_failure "unexpected icon read");
    read_fast_travel_icons = (fun () -> assert_failure "unexpected icon read");
    read_map_window = (fun () -> None);
    read_ride = (fun () -> assert_failure "unexpected ride read");
    read_orthworm = (fun () -> assert_failure "unexpected Orthworm read");
    read_gym_icon = (fun () -> assert_failure "unexpected Gym icon read");
    read_objective_marker =
      (fun () -> assert_failure "unexpected objective marker read");
    read_wild_ball = (fun () -> assert_failure "unexpected ball button read");
    read_talk_menu = (fun () -> assert_failure "unexpected talk menu read");
    move_to_lead_card = (fun () -> assert_failure "unexpected menu cursor");
    read_lead_fainted = (fun () -> assert_failure "unexpected lead card read");
    last_flee = (fun () -> None);
    record_flee = ignore;
    minimap_unlocked = (fun () -> false);
    record_minimap_unlocked = ignore;
    delays = Sv_motion.Loop_delays.on_console;
    submit;
    queue = (fun _ -> assert_failure "unexpected queue");
    wait_until = (fun _ -> assert_failure "unexpected wait");
    race = (fun _ ~stop:_ -> assert_failure "unexpected race");
    race_battle = (fun _ ~stop:_ -> assert_failure "unexpected race_battle");
    race_dodging =
      (fun _ ~walk:_ ~probes:_ ~started:_ ~stop:_ ~keep:_ ->
        assert_failure "unexpected race_dodging");
    with_way = (fun ~route:_ _ -> assert_failure "unexpected with_way");
    race_corridor = (fun _ ~stop:_ -> assert_failure "unexpected race_corridor");
    now = (fun () -> !clock);
    log = ignore;
  }

let test_ensure_overworld_waits_for_clear_screen _ =
  let clear = { WT.nothing with overworld = true } in
  let screens =
    ref
      [
        WT.nothing;
        { clear with dialog = Finished };
        { clear with menu_open = true };
        { clear with map = Fixed };
        clear;
      ]
  in
  let read_screen () =
    match !screens with
    | screen :: rest ->
        screens := rest;
        screen
    | [] -> assert_failure "unexpected screen read"
  in
  let steps = fake_overworld_game_steps read_screen in
  assert_equal (Ok ()) (WT.ensure_overworld steps ~name:"arrival");
  assert_equal [] !screens

let test_ensure_overworld_times_out_in_dialog _ =
  let read_screen () =
    { WT.nothing with overworld = true; dialog = Finished }
  in
  let steps = fake_overworld_game_steps read_screen in
  let result =
    WT.ensure_overworld steps ~name:"arrival"
    |> Result.map_error (fun (cause : Engine_run.Failure.cause) -> cause.code)
  in
  assert_equal (Error "overworld_failed") result

(* What a walk sends, as the controller would see it: a Plus or L press with
   its hold and release, a B or X press, B held with the stick (a jump), the left
   stick clicked with the stick (a dash), a stick hold (a press of no button)
   and a wait. *)
type sent =
  | Plus of { hold_ms : int; cooldown_ms : int }
  | L of { hold_ms : int; cooldown_ms : int }
  | B
  | X
  | Jump of { hold_ms : int }
  | Dash_click of { hold_ms : int }
  | Stick of { hold_ms : int }
  | Another_press
  | Wait of { wait_ms : int }
[@@deriving show { with_path = false }]

let sent_of = function
  | Wire.Press { buttons = [ Wire.Plus ]; hold_ms; cooldown_ms; _ } ->
      Plus { hold_ms; cooldown_ms }
  | Wire.Press { buttons = [ Wire.L ]; hold_ms; cooldown_ms; _ } ->
      L { hold_ms; cooldown_ms }
  | Wire.Press { buttons = [ Wire.B ]; left_stick = Some _; hold_ms; _ } ->
      Jump { hold_ms }
  | Wire.Press { buttons = [ Wire.B ]; _ } -> B
  | Wire.Press { buttons = [ Wire.X ]; _ } -> X
  | Wire.Press { buttons = [ Wire.LStick ]; left_stick = Some _; hold_ms; _ } ->
      Dash_click { hold_ms }
  | Wire.Press { buttons = []; hold_ms; _ } -> Stick { hold_ms }
  | Wire.Press _ -> Another_press
  | Wire.Wait { wait_ms } -> Wait { wait_ms }

let sent_printer = [%show: sent list]
let mount = Plus { hold_ms = 160; cooldown_ms = 1500 }
let get_off = Plus { hold_ms = 160; cooldown_ms = 1200 }

(* The game a walk's travel meets: the overworld with no dialog until X opens
   the main menu, whose ride row reads [ride] (by default how the player
   travels: [riding], which Plus flips) and which B closes. Where [refuse],
   Plus brings up a dialog box ("no ride here") instead, which B closes. A race
   sees the minimap gone at once, which stops a door's push but not a hold
   that never saw it. A [scene] the game starts shows a dialog box, over which
   X opens nothing; with [x_dropped] X opens nothing at all. [sent] holds every
   press, waits left out. *)
type scene = No_scene | Scene_shown | Scene_after_stick

let recording_game_steps ?(riding = false) ?(refuse = false) ?ride
    ?(scene = No_scene) ?(x_dropped = false) () =
  let sent = ref [] and riding = ref riding and clock = ref 0. in
  let menu = ref false and dialog = ref (scene = Scene_shown) in
  let press c =
    match sent_of c with
    | Wait { wait_ms } -> clock := !clock +. float_of_int wait_ms
    | s ->
        clock := !clock +. 1000.;
        (match s with
        | X when !dialog || x_dropped -> ()
        | X -> menu := true
        | Stick _ when scene = Scene_after_stick -> dialog := true
        | B when !dialog -> dialog := false
        | B -> menu := false
        | Plus _ when refuse -> dialog := true
        | Plus _ -> riding := not !riding
        | _ -> ());
        sent := !sent @ [ s ]
  in
  let record = List.iter press in
  let read_ride () =
    match ride with
    | _ when not !menu -> None
    | Some r -> r
    | None -> Some (if !riding then Ride_indicator.Riding else On_foot)
  in
  let steps : WT.game_steps =
    {
      read_screen =
        (fun () ->
          {
            WT.nothing with
            overworld = not !menu;
            menu_open = !menu;
            dialog = (if !dialog then Finished else No_dialog);
          });
      read_position =
        (fun ~map:_ ~last:_ -> assert_failure "unexpected position read");
      read_battle_slot = (fun () -> assert_failure "unexpected battle read");
      read_map_position = (fun ~map:_ ~around:_ -> None);
      read_north_by_map = (fun () -> None);
      on_land = (fun ~map:_ _ -> None);
      read_move_slot = (fun () -> assert_failure "unexpected move read");
      read_next_pokemon_prompt =
        (fun () -> assert_failure "unexpected prompt read");
      level_up = unexpected_level_up;
      read_pokecenter_icons = (fun () -> assert_failure "unexpected icon read");
      read_fast_travel_icons = (fun () -> assert_failure "unexpected icon read");
      read_map_window = (fun () -> None);
      read_ride;
      read_orthworm = (fun () -> assert_failure "unexpected Orthworm read");
      read_gym_icon = (fun () -> assert_failure "unexpected Gym icon read");
      read_objective_marker =
        (fun () -> assert_failure "unexpected objective marker read");
      read_wild_ball = (fun () -> assert_failure "unexpected ball button read");
      read_talk_menu = (fun () -> assert_failure "unexpected talk menu read");
      move_to_lead_card = (fun () -> assert_failure "unexpected menu cursor");
      read_lead_fainted = (fun () -> assert_failure "unexpected lead card read");
      last_flee = (fun () -> None);
      record_flee = ignore;
      minimap_unlocked = (fun () -> false);
      record_minimap_unlocked = ignore;
      delays = Sv_motion.Loop_delays.on_console;
      submit = record;
      queue = record;
      wait_until = ignore;
      race =
        (fun cs ~stop ->
          record cs;
          stop WT.nothing);
      race_battle = (fun _ ~stop:_ -> assert_failure "unexpected race_battle");
      race_dodging =
        (fun _ ~walk:_ ~probes:_ ~started:_ ~stop:_ ~keep:_ ->
          assert_failure "unexpected race_dodging");
      with_way = (fun ~route:_ _ -> assert_failure "unexpected with_way");
      race_corridor =
        (fun _ ~stop:_ -> assert_failure "unexpected race_corridor");
      now = (fun () -> !clock);
      log = ignore;
    }
  in
  (steps, sent)

(* The main menu opened and closed to read the ride row. *)
let menu_read = [ X; B ]

(* [sent] with each run of one press (a mash) as one. *)
let rec squash = function
  | a :: (b :: _ as rest) when a = b -> squash rest
  | a :: rest -> a :: squash rest
  | [] -> []

let forward ?until (by : Sv_rules.Walk_args.travel) : Sv_rules.Walk_args.t =
  {
    Sv_rules.Walk_args.default with
    by;
    path =
      Sticks
        [
          {
            x = 0.;
            y = 1.;
            right_stick = (0., 0.);
            hold_ms = 2000;
            jump = false;
            dash = false;
          };
        ];
    until;
  }

let travel_printer = Sv_rules.Walk_args.travel_name

(* A walk from a known travel; how it ends, which a walk always knows. *)
let walk_known steps ~name ~from ~ends_on_foot walk =
  WT.walk steps ~name ~from:(Sv_walk.Travel_change.Known from) ~ends_on_foot
    walk
  |> Result.map (function
       | Sv_walk.Travel_change.Known travel -> travel
       | Maybe_mounted -> assert_failure "a walk ended Maybe_mounted")

let walks_to ?until ~from ?riding ?(ends_on_foot = false) by ~sends ~after _ =
  let riding = Option.value riding ~default:(Sv_rules.Walk_args.mounted from) in
  let steps, sent = recording_game_steps ~riding () in
  assert_that
    (walk_known steps ~name:"w" ~from ~ends_on_foot (forward ?until by))
    (is_ok_and_holds (equal_to ~printer:travel_printer after));
  assert_that !sent (equal_to ~printer:sent_printer sends)

(* A stick move with "jump" holds B with the stick, as the fork boards
   Cascarrafa's lift (checkpoint 35). *)
let test_jump_holds_b _ =
  let steps, sent = recording_game_steps ~riding:true () in
  let walk : Sv_rules.Walk_args.t =
    {
      Sv_rules.Walk_args.default with
      by = Ride;
      path =
        Sticks
          [
            {
              x = 0.;
              y = 1.;
              right_stick = (0., 0.);
              hold_ms = 1600;
              jump = true;
              dash = false;
            };
          ];
    }
  in
  ignore (walk_known steps ~name:"w" ~from:Ride ~ends_on_foot:false walk);
  assert_that !sent (equal_to ~printer:sent_printer [ Jump { hold_ms = 1600 } ])

(* Timed sticks play every move back to back, with no rest after a hold, and
   go on past a dialog the first move brings up, as the fork's recorded Snow
   Slope Run (checkpoint 76). *)
let test_timed_sticks_back_to_back _ =
  let steps, _ = recording_game_steps ~scene:Scene_after_stick () in
  let holds = ref [] in
  let submit cs =
    List.iter
      (function
        | Wire.Press { hold_ms; cooldown_ms; _ } ->
            holds := !holds @ [ (hold_ms, cooldown_ms) ]
        | Wire.Wait _ -> ())
      cs;
    steps.submit cs
  in
  let walk : Sv_rules.Walk_args.t =
    {
      Sv_rules.Walk_args.default with
      path =
        Timed_sticks
          [
            {
              x = 0.;
              y = 1.;
              right_stick = (0., 0.);
              hold_ms = 2412;
              jump = false;
              dash = false;
            };
            {
              x = 0.;
              y = 0.;
              right_stick = (0., 0.);
              hold_ms = 3612;
              jump = false;
              dash = false;
            };
            {
              x = -1.;
              y = 1.;
              right_stick = (0., 0.);
              hold_ms = 2861;
              jump = false;
              dash = false;
            };
          ];
    }
  in
  ignore
    (walk_known { steps with submit } ~name:"w" ~from:On_foot
       ~ends_on_foot:false walk);
  assert_that !holds
    (equal_to ~printer:[%show: (int * int) list]
       [ (2412, 0); (3612, 0); (2861, 0) ])

let tilt = Option.map (fun (s : Wire.stick) -> (s :> float * float))

(* Timed sticks go out as one batch, each move with both sticks (a centred
   right stick left out): a recorded hand run turns the camera as it walks. *)
let test_timed_sticks_send_both_sticks_in_one_batch _ =
  let steps, _ = recording_game_steps ~scene:Scene_after_stick () in
  let batches = ref [] in
  let press = function
    | Wire.Press { left_stick; right_stick; hold_ms; _ } ->
        Some (tilt left_stick, tilt right_stick, hold_ms)
    | Wire.Wait _ -> None
  in
  let submit cs =
    batches := !batches @ [ List.filter_map press cs ];
    steps.submit cs
  in
  let move x y right_stick hold_ms : Sv_rules.Walk_args.stick_move =
    { x; y; right_stick; hold_ms; jump = false; dash = false }
  in
  let walk : Sv_rules.Walk_args.t =
    {
      Sv_rules.Walk_args.default with
      path =
        Timed_sticks
          [
            move 0. 1. (-0.5, 0.25) 120;
            move 0. 0. (0., 0.) 0;
            move 1. 0. (0., 0.) 300;
          ];
    }
  in
  ignore
    (walk_known { steps with submit } ~name:"w" ~from:On_foot
       ~ends_on_foot:false walk);
  assert_that !batches
    (equal_to
       ~printer:
         [%show:
           ((float * float) option * (float * float) option * int) list list]
       [
         [ (Some (0., 1.), Some (-0.5, 0.25), 120); (Some (1., 0.), None, 300) ];
       ])

(* A timed stick move that dashes holds the left stick's click with the stick,
   as the hand drives dash on a ride. *)
let test_timed_sticks_dash_clicks_the_left_stick _ =
  let steps, sent = recording_game_steps ~riding:true () in
  let move dash hold_ms : Sv_rules.Walk_args.stick_move =
    { x = 0.; y = 1.; right_stick = (0., 0.); hold_ms; jump = false; dash }
  in
  let walk : Sv_rules.Walk_args.t =
    {
      Sv_rules.Walk_args.default with
      by = Ride;
      path = Timed_sticks [ move false 400; move true 1200 ];
    }
  in
  ignore (walk_known steps ~name:"w" ~from:Ride ~ends_on_foot:false walk);
  assert_that !sent
    (equal_to ~printer:sent_printer
       [ Stick { hold_ms = 400 }; Dash_click { hold_ms = 1200 } ])

(* A walk that ends looking for Orthworm, reading [frames] one by one (100 ms
   each, then no Orthworm): passes on 2 in a row within 3 s, else
   walk_no_end. *)
let looks_for_orthworm frames =
  let steps, _ = recording_game_steps ~riding:true () in
  let clock = ref 0. and left = ref frames in
  let read_orthworm () =
    clock := !clock +. 100.;
    match !left with
    | seen :: rest ->
        left := rest;
        seen
    | [] -> false
  in
  let steps = { steps with read_orthworm; now = (fun () -> !clock) } in
  walk_known steps ~name:"w" ~from:Ride ~ends_on_foot:false
    (forward ~until:Orthworm_in_sight Ride)
  |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)

let orthworm_twice_in_a_row _ =
  assert_that
    (looks_for_orthworm [ false; true; false; true; true ])
    (is_ok_and_holds (equal_to ~printer:travel_printer Ride))

let orthworm_never_twice _ =
  assert_that
    (looks_for_orthworm (List.init 40 (fun i -> i mod 2 = 0)))
    (is_error_and_holds (equal_to ~printer:Fun.id "walk_no_end"))

(* A dash leg south: the minimap's N reads pi, so the camera faces south
   with no push. *)
let dash_south ?(ends_on_foot = false) ~from ~walk_ms ~sends ~after _ =
  let riding = Sv_rules.Walk_args.mounted from in
  let steps, sent = recording_game_steps ~riding () in
  let steps =
    {
      steps with
      read_screen =
        (fun () -> { (steps.read_screen ()) with north = Some Float.pi });
    }
  in
  let walk : Sv_rules.Walk_args.t =
    {
      Sv_rules.Walk_args.default with
      by = Ride_dash;
      path = Legs [ { angle_deg = 180.; walk_ms } ];
    }
  in
  assert_that
    (walk_known steps ~name:"w" ~from ~ends_on_foot walk)
    (is_ok_and_holds (equal_to ~printer:travel_printer after));
  assert_that !sent (equal_to ~printer:sent_printer sends)

let dash_hold = [ Stick { hold_ms = 400 }; Dash_click { hold_ms = 1600 } ]

(* Two dash legs south then west: one charge, the camera turned once (to
   the first leg, here already south), the second leg steered by the stick
   alone, the click held throughout. *)
let test_dash_two_legs_one_charge _ =
  let steps, sent = recording_game_steps ~riding:true () in
  let steps =
    {
      steps with
      read_screen =
        (fun () -> { (steps.read_screen ()) with north = Some Float.pi });
    }
  in
  let walk : Sv_rules.Walk_args.t =
    {
      Sv_rules.Walk_args.default with
      by = Ride_dash;
      path =
        Legs
          [
            { angle_deg = 180.; walk_ms = 2000 };
            { angle_deg = 270.; walk_ms = 1000 };
          ];
    }
  in
  assert_that
    (walk_known steps ~name:"w" ~from:Ride_dash ~ends_on_foot:false walk)
    (is_ok_and_holds
       (equal_to ~printer:travel_printer Sv_rules.Walk_args.Ride_dash));
  assert_that !sent
    (equal_to ~printer:sent_printer
       (dash_hold @ [ Dash_click { hold_ms = 1000 } ]))

let steered legs ~hold_ms =
  let legs =
    List.map
      (fun (angle_deg, walk_ms) : Sv_rules.Walk_args.leg ->
        { angle_deg; walk_ms })
      legs
  in
  let sent = ref [] in
  Sv_actions.Story_input.dash_steered ~legs ~release_ms:0
    (fun ps -> sent := !sent @ ps)
    ~hold_ms;
  List.map
    (function
      | Wire.Press { left_stick; hold_ms; buttons; _ } ->
          (left_stick, hold_ms, buttons)
      | Wire.Wait _ -> assert_failure "a dash waits for nothing")
    !sent

(* Facing north, a leg east is the stick pushed right. *)
let test_dash_steer_right _ =
  let sent = steered [ (0., 1000); (90., 500) ] ~hold_ms:1500 in
  assert_that
    (List.map (fun (_, ms, b) -> (ms, b)) sent)
    (equal_to [ (400, []); (600, [ Wire.LStick ]); (500, [ Wire.LStick ]) ]);
  match List.rev sent with
  | (Some right, _, _) :: _ ->
      let x, y = (right :> float * float) in
      assert_that
        (x, Float.round y)
        (equal_to ~printer:[%show: float * float] (1., 0.))
  | _ -> assert_failure "no stick on the last leg"

(* A hold resumed after a battle plays only the legs' last [hold_ms], with
   no 400 ms lead. *)
let test_dash_resumed_plays_tail _ =
  let sent = steered [ (0., 1000); (90., 500) ] ~hold_ms:800 in
  assert_that
    (List.map (fun (_, ms, b) -> (ms, b)) sent)
    (equal_to [ (300, [ Wire.LStick ]); (500, [ Wire.LStick ]) ])

let dash_cases =
  [
    "riding, a dash leg holds the left stick click from 400 ms in, no Plus"
    >:: dash_south ~from:Ride ~walk_ms:2000 ~sends:dash_hold ~after:Ride_dash;
    "on foot, a dash walk mounts first"
    >:: dash_south ~from:On_foot ~walk_ms:2000
          ~sends:(menu_read @ (mount :: dash_hold))
          ~after:Ride_dash;
    "a dash hold of 400 ms or less is the stick alone"
    >:: dash_south ~from:Ride_dash ~walk_ms:400
          ~sends:[ Stick { hold_ms = 400 } ]
          ~after:Ride_dash;
    "the checkpoint's last walk, a dash, gets off at its end"
    >:: dash_south ~from:Ride_dash ~ends_on_foot:true ~walk_ms:2000
          ~sends:(dash_hold @ menu_read @ [ get_off ])
          ~after:On_foot;
    "two dash legs are one charge, the second steered by the stick"
    >:: test_dash_two_legs_one_charge;
    "a steered dash leg 90 degrees right pushes the stick right"
    >:: test_dash_steer_right;
    "a resumed steered dash plays only its last hold_ms"
    >:: test_dash_resumed_plays_tail;
    "dashing, a ride walk presses no Plus"
    >:: walks_to ~from:Ride_dash Ride
          ~sends:[ Stick { hold_ms = 2000 } ]
          ~after:Ride;
  ]

(* A ride walk, then another event (a titan battle), then a ride walk: the
   second reads the ride row, as the battle may have left the player on foot
   ([riding] after it). [ride] is what the menu's ride row reads, if not
   the truth. *)
let ride_after_event ?ride ?(by = Sv_rules.Walk_args.Ride) ~riding ~sends _ =
  let steps, sent = recording_game_steps ?ride ~riding () in
  let module TC = Sv_walk.Travel_change in
  let from = TC.after_other_event (Known Ride) in
  assert_that
    (WT.walk steps ~name:"w" ~from ~ends_on_foot:false (forward by))
    (is_ok_and_holds (equal_to (TC.Known by)));
  assert_that !sent (equal_to ~printer:sent_printer sends)

let travel_cases =
  [
    "a ride walk after a battle that left the player on foot mounts"
    >:: ride_after_event ~riding:false
          ~sends:(menu_read @ [ mount; Stick { hold_ms = 2000 } ]);
    "a ride walk after a battle that kept the ride presses no Plus"
    >:: ride_after_event ~riding:true
          ~sends:(menu_read @ [ Stick { hold_ms = 2000 } ]);
    "after a ride and another event, a ride row that reads neither keeps the \
     ride (no Plus)"
    >:: ride_after_event ~ride:None ~riding:true
          ~sends:(menu_read @ [ Stick { hold_ms = 2000 } ]);
    "after a ride and another event, a ride row that reads neither: Plus to \
     walk on foot"
    >:: ride_after_event ~ride:None ~by:On_foot ~riding:true
          ~sends:(menu_read @ [ get_off; Stick { hold_ms = 2000 } ]);
    "a jump stick move holds B with the stick" >:: test_jump_holds_b;
    "timed sticks play back to back past a dialog"
    >:: test_timed_sticks_back_to_back;
    "timed sticks send both sticks in one batch"
    >:: test_timed_sticks_send_both_sticks_in_one_batch;
    "a timed stick move that dashes clicks the left stick"
    >:: test_timed_sticks_dash_clicks_the_left_stick;
    "Orthworm on two frames in a row ends the walk" >:: orthworm_twice_in_a_row;
    "Orthworm never twice in a row: walk_no_end" >:: orthworm_never_twice;
    "on foot, a ride walk mounts first (the menu read, Plus, 1.5 s)"
    >:: walks_to ~from:On_foot Ride
          ~sends:(menu_read @ [ mount; Stick { hold_ms = 2000 } ])
          ~after:Ride;
    "riding where on foot was tracked, a ride walk presses no Plus"
    >:: walks_to ~from:On_foot ~riding:true Ride
          ~sends:(menu_read @ [ Stick { hold_ms = 2000 } ])
          ~after:Ride;
    "riding already, a ride walk presses no Plus"
    >:: walks_to ~from:Ride Ride ~sends:[ Stick { hold_ms = 2000 } ] ~after:Ride;
    "riding, a walk on foot gets off first (the menu read, Plus, 1.2 s)"
    >:: walks_to ~from:Ride On_foot
          ~sends:(menu_read @ [ get_off; Stick { hold_ms = 2000 } ])
          ~after:On_foot;
    "on foot where a ride was tracked (it ended), no Plus"
    >:: walks_to ~from:Ride ~riding:false On_foot
          ~sends:(menu_read @ [ Stick { hold_ms = 2000 } ])
          ~after:On_foot;
    "on foot, a walk on foot presses no Plus"
    >:: walks_to ~from:On_foot On_foot
          ~sends:[ Stick { hold_ms = 2000 } ]
          ~after:On_foot;
    "the checkpoint's last walk, a ride, gets off at its end"
    >:: walks_to ~from:On_foot ~ends_on_foot:true Ride
          ~sends:
            (menu_read
            @ [ mount; Stick { hold_ms = 2000 } ]
            @ menu_read @ [ get_off ])
          ~after:On_foot;
    "a ride through a door ends on foot with no Plus after"
    >:: walks_to ~until:Enter_door ~from:Ride ~ends_on_foot:true Ride
          ~sends:[ Stick { hold_ms = 2000 }; Stick { hold_ms = 1600 } ]
          ~after:On_foot;
  ]

(* A mount the game refuses: Plus brings up a dialog box ("no ride here"),
   which B closes. The walk fails with [mount_refused], naming the walk, and
   plays nothing of its path. *)
let mount_refused _ =
  let steps, sent = recording_game_steps ~refuse:true () in
  let result =
    walk_known steps ~name:"ride_on_bridge" ~from:On_foot ~ends_on_foot:false
      (forward Ride)
    |> Result.map_error (fun (c : Engine_run.Failure.cause) ->
           (c.code, String.starts_with ~prefix:"SV ride_on_bridge: " c.detail))
  in
  assert_that result
    (is_error_and_holds
       (equal_to
          ~printer:(fun (code, named) -> Printf.sprintf "%s %b" code named)
          ("mount_refused", true)));
  assert_that (squash !sent)
    (equal_to ~printer:sent_printer (menu_read @ [ mount; B ]))

(* A dialog box left on screen before a ride (a refusal at a counter, "can't
   ride here"): B closes it and the menu is read again, and the ride goes on
   instead of taking the dialog for a talk and ending unwalked. *)
let dialog_before_ride_is_closed _ =
  let steps, sent = recording_game_steps ~scene:Scene_shown () in
  assert_that
    (walk_known steps ~name:"w" ~from:On_foot ~ends_on_foot:false (forward Ride))
    (is_ok_and_holds (equal_to ~printer:travel_printer Ride));
  assert_that (squash !sent)
    (equal_to ~printer:sent_printer
       ([ X; B ] @ menu_read @ [ mount; Stick { hold_ms = 2000 } ]))

(* A ride row that reads neither: Plus to get off, as tracked. On foot after
   all, where no ride is allowed, the dialog it brings up is closed and the
   walk goes on, on foot. *)
let get_off_refused _ =
  let steps, sent = recording_game_steps ~refuse:true ~ride:None () in
  assert_that
    (walk_known steps ~name:"w" ~from:Ride ~ends_on_foot:false (forward On_foot))
    (is_ok_and_holds (equal_to ~printer:travel_printer On_foot));
  assert_that (squash !sent)
    (equal_to ~printer:sent_printer
       (menu_read @ [ get_off; B; Stick { hold_ms = 2000 } ]))

let recentered _ =
  let steps, sent = recording_game_steps () in
  let walk = { (forward Ride) with recenter = true } in
  assert_that
    (walk_known steps ~name:"w" ~from:On_foot ~ends_on_foot:false walk)
    (is_ok_and_holds (equal_to ~printer:travel_printer Ride));
  assert_that !sent
    (equal_to ~printer:sent_printer
       (menu_read
       @ [
           mount;
           L { hold_ms = 160; cooldown_ms = 800 };
           Stick { hold_ms = 2000 };
         ]))

let dismount_event ?scene ~riding ~sends _ =
  let steps, sent = recording_game_steps ?scene ~riding () in
  assert_that (WT.dismount steps ~name:"get_off_ride") (equal_to (Ok ()));
  assert_that !sent (equal_to ~printer:sent_printer sends)

(* A scene the game starts during a ride walk's stick:
   the change at its end meets the dialog box, not the main menu. The walk is
   done with no B and no Plus, the box left for the plan's next event. *)
let scene_ends_walk _ =
  let steps, sent = recording_game_steps ~scene:Scene_after_stick () in
  assert_that
    (walk_known steps ~name:"w" ~from:Ride ~ends_on_foot:true (forward Ride))
    (is_ok_and_holds (equal_to ~printer:travel_printer Ride));
  assert_that !sent
    (equal_to ~printer:sent_printer [ Stick { hold_ms = 2000 }; X ])

(* X opens nothing, with nothing else on screen: [menu_failed] after a
   minute of X each time the overworld shows. *)
let menu_never_opens _ =
  let steps, sent = recording_game_steps ~x_dropped:true () in
  let result =
    walk_known steps ~name:"w" ~from:On_foot ~ends_on_foot:false (forward Ride)
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  assert_that result
    (is_error_and_holds (equal_to ~printer:Fun.id "menu_failed"));
  assert_that (List.for_all (( = ) X) !sent) (equal_to true)

(* A ride leg south of 10 s cut into after [cut_ms] by what [after_cut]
   scripts: each race sees the overworld, then (while [cuts] lasts) the
   minimap gone. A wild battle's menu shows until the first press; a talk's
   dialog box stays. Waits and presses move the clock. *)
type leg_game = {
  mutable cuts : int;
  mutable battle : bool;
  mutable talk : bool;
  mutable clock : float;
  mutable holds : int list;
  mutable presses : sent list;
  mutable lines : string list;
}

let leg_screen g =
  {
    WT.nothing with
    overworld = not (g.battle || g.talk);
    dialog = (if g.talk then Finished else No_dialog);
    north = Some Float.pi;
  }

let leg_send g = function
  | Wire.Wait { wait_ms } -> g.clock <- g.clock +. float_of_int wait_ms
  | c -> (
      match sent_of c with
      | Stick { hold_ms } -> g.holds <- g.holds @ [ hold_ms ]
      | other ->
          g.battle <- false;
          g.clock <- g.clock +. 1000.;
          g.presses <- g.presses @ [ other ])

let leg_level_up g =
  Sv_actions.Battle_level_up_steps.make
    ~read_screen:(fun () ->
      {
        scene = Not_shown;
        dialog = No_dialog;
        yes_no = false;
        choice = Not_shown;
        forget_cursor = None;
      })
    ~submit:(List.iter (leg_send g))
    ~now:(fun () -> g.clock)
    ~log:ignore

let leg_game_steps g ~cut_ms ~after_cut : WT.game_steps =
  let steps, _ = recording_game_steps () in
  let race cs ~stop =
    List.iter (leg_send g) cs;
    ignore (stop { WT.nothing with overworld = true } : bool);
    if g.cuts = 0 then false
    else (
      g.cuts <- g.cuts - 1;
      g.clock <- g.clock +. float_of_int cut_ms;
      after_cut g;
      stop WT.nothing)
  in
  {
    steps with
    read_screen = (fun () -> leg_screen g);
    read_battle_slot = (fun () -> if g.battle then Some 0 else None);
    read_move_slot = (fun () -> None);
    read_next_pokemon_prompt = (fun () -> None);
    level_up = leg_level_up g;
    submit = List.iter (leg_send g);
    race;
    now = (fun () -> g.clock);
    log = (fun line -> g.lines <- g.lines @ [ line ]);
  }

let ride_leg_south : Sv_rules.Walk_args.t =
  {
    Sv_rules.Walk_args.default with
    by = Ride;
    path = Legs [ { angle_deg = 180.; walk_ms = 10_000 } ];
  }

let leg_game ~cuts =
  {
    cuts;
    battle = false;
    talk = false;
    clock = 0.;
    holds = [];
    presses = [];
    lines = [];
  }

let holds_printer = [%show: int list]

(* A wild battle 4 s into the leg: fought, then the 6 s left. *)
let leg_resumes_after_a_battle _ =
  let g = leg_game ~cuts:1 in
  let steps =
    leg_game_steps g ~cut_ms:4_000 ~after_cut:(fun g -> g.battle <- true)
  in
  assert_that
    (walk_known steps ~name:"w" ~from:Ride ~ends_on_foot:false ride_leg_south)
    (is_ok_and_holds (equal_to ~printer:travel_printer Ride));
  assert_that g.holds (equal_to ~printer:holds_printer [ 10_000; 6_000 ]);
  assert_that
    (List.filter (String.starts_with ~prefix:"SV w: ") g.lines)
    (equal_to ~printer:[%show: string list]
       [
         "SV w: wild battle interrupted the walk; fighting.";
         "SV w: won wild battle in 1 turn(s); back in the overworld.";
         "SV w: resuming the hold after a wild battle: 6000 ms left.";
       ])

(* The minimap gone and back at once, again and again: [leg_interrupted]
   after 3 resumes. *)
let leg_interrupted_again_and_again _ =
  let g = leg_game ~cuts:10 in
  let steps = leg_game_steps g ~cut_ms:100 ~after_cut:ignore in
  assert_that
    (walk_known steps ~name:"w" ~from:Ride ~ends_on_foot:false ride_leg_south
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code))
    (is_error_and_holds (equal_to ~printer:Fun.id "leg_interrupted"));
  assert_that g.holds
    (equal_to ~printer:holds_printer [ 10_000; 9_900; 9_800; 9_700 ])

(* A talk cuts the leg: no resume, and the next leg is skipped. *)
let leg_ends_at_a_talk _ =
  let g = leg_game ~cuts:1 in
  let steps =
    leg_game_steps g ~cut_ms:4_000 ~after_cut:(fun g -> g.talk <- true)
  in
  let walk =
    {
      ride_leg_south with
      path =
        Legs
          [
            { angle_deg = 180.; walk_ms = 10_000 };
            { angle_deg = 180.; walk_ms = 3_000 };
          ];
    }
  in
  assert_that
    (walk_known steps ~name:"w" ~from:Ride ~ends_on_foot:false walk)
    (is_ok_and_holds (equal_to ~printer:travel_printer Ride));
  assert_that g.holds (equal_to ~printer:holds_printer [ 10_000 ]);
  assert_that g.presses (equal_to ~printer:sent_printer [])

(* On foot (a door, a ladder), the leg is one hold whatever shows. *)
let leg_on_foot_runs_through _ =
  let g = leg_game ~cuts:0 in
  let steps = leg_game_steps g ~cut_ms:0 ~after_cut:ignore in
  let steps =
    { steps with race = (fun _ ~stop:_ -> assert_failure "no race on foot") }
  in
  assert_that
    (walk_known steps ~name:"w" ~from:On_foot ~ends_on_foot:false
       { ride_leg_south with by = On_foot })
    (is_ok_and_holds (equal_to ~printer:travel_printer On_foot));
  assert_that g.holds (equal_to ~printer:holds_printer [ 10_000 ])

(* ensure_overworld started in a wild battle's intro (99.80 testing-2, a
   Foongus by the fence): the fade reads as the teal box printing, with no
   overworld and no battle menu, for longer than ensure_overworld's 3 s
   wait. It waits the intro out for the menu, fights, and is done once the
   overworld is back, where it failed in the intro. *)
let intro_game_steps g ~menu_at : WT.game_steps =
  let steps = leg_game_steps g ~cut_ms:0 ~after_cut:ignore in
  let in_intro () = g.battle && g.clock < menu_at in
  {
    steps with
    read_screen =
      (fun () ->
        if in_intro () then { WT.nothing with dialog = Printing }
        else leg_screen g);
    read_battle_slot =
      (fun () -> if g.battle && not (in_intro ()) then Some 0 else None);
  }

let ensure_overworld_fights_after_intro _ =
  let g = { (leg_game ~cuts:0) with battle = true } in
  let steps = intro_game_steps g ~menu_at:6_000. in
  assert_that
    (WT.ensure_overworld steps ~name:"w"
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code))
    (is_ok_and_holds (equal_to ()));
  assert_that g.presses (equal_to ~printer:sent_printer [ Another_press ]);
  assert_that
    (List.filter (String.starts_with ~prefix:"SV w: ") g.lines)
    (equal_to ~printer:[%show: string list]
       [
         "SV w: wild battle interrupted the walk; fighting.";
         "SV w: won wild battle in 1 turn(s); back in the overworld.";
       ])

(* The ride row's check meets a wild battle: the first X starts one, whose menu
   shows until the first press in it; X after it opens the main menu, whose
   ride row reads on foot, and B closes it. *)
let battle_at_menu_steps g : WT.game_steps =
  let steps = leg_game_steps g ~cut_ms:0 ~after_cut:ignore in
  let menu = ref false and xs = ref 0 in
  let pressed s =
    g.clock <- g.clock +. 1000.;
    g.presses <- g.presses @ [ s ]
  in
  let send c =
    match sent_of c with
    | X ->
        incr xs;
        pressed X;
        if !xs = 1 then g.battle <- true else menu := true
    | B when !menu ->
        pressed B;
        menu := false
    | _ -> leg_send g c
  in
  {
    steps with
    read_screen =
      (fun () ->
        let s = leg_screen g in
        { s with overworld = s.overworld && not !menu; menu_open = !menu });
    read_ride = (fun () -> if !menu then Some Ride_indicator.On_foot else None);
    submit = List.iter send;
  }

let ride_check_fights_a_wild_battle _ =
  let g = leg_game ~cuts:0 in
  let steps = battle_at_menu_steps g in
  assert_that
    (walk_known steps ~name:"w" ~from:On_foot ~ends_on_foot:false (forward Ride)
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code))
    (is_ok_and_holds (equal_to ~printer:travel_printer Ride));
  assert_that g.presses
    (equal_to ~printer:sent_printer [ X; Another_press; X; B; mount ]);
  assert_that g.holds (equal_to ~printer:holds_printer [ 2000 ])

let leg_cases =
  [
    "ensure_overworld in a wild battle's intro waits for the menu and fights"
    >:: ensure_overworld_fights_after_intro;
    "a wild battle cuts into a ride's leg: fought, then the time left"
    >:: leg_resumes_after_a_battle;
    "a leg cut into again and again fails (leg_interrupted)"
    >:: leg_interrupted_again_and_again;
    "a talk cuts a ride's leg: the legs left are skipped" >:: leg_ends_at_a_talk;
    "on foot, a leg is held to its end through a lost minimap"
    >:: leg_on_foot_runs_through;
    "a wild battle where the ride check opens the menu: fought, then the check"
    >:: ride_check_fights_a_wild_battle;
  ]

(* [talk_within]: a fake clock that each wait moves on; [screen] is what shows
   at a time. [off_overworld] takes [met_ms] and gives [answer]. *)
let watched ?(answer = Ok Sv_actions.Walk_interrupt.Talk_started) ?(met_ms = 0.)
    screen =
  let clock = ref 0. and met = ref 0 in
  let steps : SW.game_steps =
    {
      read_screen = (fun () -> screen !clock);
      submit = (fun _ -> clock := !clock +. 250.);
      now = (fun () -> !clock);
      failed = (fun kind msg -> Engine_run.Failure.cause kind msg);
    }
  in
  let off_overworld () =
    incr met;
    clock := !clock +. met_ms;
    answer
  in
  let talks = SW.talk_within steps ~off_overworld ~limit_ms:3000 in
  (Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code) talks, !met)

let talk_within_cases =
  let free = SW.{ dialog = false; overworld = true } in
  let box = SW.{ dialog = true; overworld = true } in
  let gone = SW.{ dialog = false; overworld = false } in
  let from ms later t = if t >= ms then later else free in
  let case name ?answer ?met_ms screen expected =
    "talk_within: " ^ name >:: fun _ ->
    assert_equal ~printer:[%show: (bool, string) result * int] expected
      (watched ?answer ?met_ms screen)
  in
  let battle_over = Ok Sv_actions.Walk_interrupt.Battle_over in
  let battle_then later t =
    if t < 1_000. then free else if t < 6_000. then gone else later t
  in
  [
    case "a dialog box 1 s in" (from 1_000. box) (Ok true, 0);
    case "a scene that took the overworld" (from 1_000. gone) (Ok true, 1);
    case "the free overworld for the whole watch" (fun _ -> free) (Ok false, 0);
    case "a talk after the watch is not seen" (from 5_000. box) (Ok false, 0);
    case "a wild battle is no talk" ~answer:battle_over ~met_ms:5_000.
      (battle_then (fun _ -> free))
      (Ok false, 1);
    case "a box in a battle is no talk" ~answer:battle_over ~met_ms:5_000.
      (fun t -> if t < 5_000. then { gone with dialog = true } else free)
      (Ok false, 1);
    case "a talk 2 s after a wild battle" ~answer:battle_over ~met_ms:5_000.
      (battle_then (from 8_000. box))
      (Ok true, 1);
    case "a battle's failure is passed on"
      ~answer:(Error (Engine_run.Failure.cause "blackout" "lost"))
      (from 1_000. gone) (Error "blackout", 1);
  ]

let () =
  run_test_tt_main
    ("SV story_walk"
    >::: travel_cases @ dash_cases @ leg_cases @ talk_within_cases
         @ [
             "a mount the game refuses fails the walk (mount_refused)"
             >:: mount_refused;
             "a dialog before a ride is closed and the menu read again"
             >:: dialog_before_ride_is_closed;
             "recenter: L after the mount, before the path" >:: recentered;
             "a ride row that reads neither: Plus, a refusal closed"
             >:: get_off_refused;
             "a dismount event: the menu read, Plus, then 1.5 s"
             >:: dismount_event ~riding:true ~sends:(menu_read @ [ mount ]);
             "a dismount event on foot already: no Plus"
             >:: dismount_event ~riding:false ~sends:menu_read;
             "a dismount event over a dialog box: done, no B, no Plus"
             >:: dismount_event ~scene:Scene_shown ~riding:true ~sends:[ X ];
             "a scene the walk runs into ends it before the change at its end"
             >:: scene_ends_walk;
             "the menu never opening, nothing else shown, fails (menu_failed)"
             >:: menu_never_opens;
           ]
         @ [
             "talk presses A until a dialog, then mashes to the overworld"
             >:: test_talk_presses_a_until_dialog_then_races;
             "talk fails as talk_failed when no dialog shows"
             >:: test_talk_fails_without_a_dialog;
             "ensure_overworld waits without controller input"
             >:: test_ensure_overworld_waits_for_clear_screen;
             "ensure_overworld fails when dialogue persists"
             >:: test_ensure_overworld_times_out_in_dialog;
             "already in dialog skips race" >:: test_already_in_dialog;
             "directional sends one continuous hold and stops on dialog"
             >:: test_directional_stops_on_dialog;
             "spam_a sends continuous taps and returns walk_failed on timeout"
             >:: test_spam_a_and_timeout;
             "enter_door succeeds on first push without side-stepping"
             >:: test_enter_door_first_push;
             "enter_door side-steps on retry and returns door_failed when \
              blocked" >:: test_enter_door_side_step_and_fail;
             "talk probe side-steps and fails"
             >:: test_talk_probe_side_steps_and_fails;
             "a battle stops a talk probe" >:: test_talk_probe_stops_at_a_battle;
             "a talk probe waits for the box to fade in"
             >:: test_talk_probe_waits_for_the_box;
             "mash_until_overworld with race stops immediately on overworld"
             >:: test_mash_race_stops_on_overworld;
             "mash_until_overworld with race skips when already in overworld"
             >:: test_mash_race_skips_when_already_overworld;
             "a flash of the map does not end the mash"
             >:: test_mash_goes_on_after_a_flash_of_the_map;
             "a mash begun on a flash of the map"
             >:: test_mash_begun_on_a_flash_of_the_map;
             "mash_until_overworld with race returns overworld_failed on \
              timeout" >:: test_mash_race_timeout;
             "mash_until_overworld's timeout names the button"
             >:: test_mash_timeout_names_button;
           ])

(* Sv_walk.Walk_and_talk: legs with ["stay_centred": {"max_ratio": 0.6}]
   (Sv_walk.Centre_watch) fail [off_centre] after two corridor reads in a row
   past the ratio; a read in range breaks the row, a frame with no read or no
   overworld neither counts nor breaks it.

   Fake: [fake_console] plays every press frame by frame (one frame per
   100 ms); the overworld shows with the minimap's N at heading 90. A race
   with the corridor's probes reads [corridor held_ms] on each frame of a
   stick hold, [held_ms] the stick's time held so far on the walk. [held]
   is the stick's whole time held. *)

open OUnit2
open Matchers
module WT = Sv_walk.Walk_and_talk

type console = { steps : WT.game_steps; held : unit -> int }

let heading_deg = 90.
let frame_ms = 100
let north_at_heading = Float.pi *. 1.5
let half_width_px = 18.

let band offset_px : Sv_readers.Minimap_corridor.t =
  { offset_px; half_width_px }

let screen ~overworld : WT.screen =
  {
    WT.nothing with
    overworld;
    north = (if overworld then Some north_at_heading else None);
  }

let fake_console ?(overworld = fun _ -> true) corridor =
  let clock = ref 0. and held = ref 0 in
  let frame ~stop ~stick =
    let s = screen ~overworld:(overworld !held) in
    let c = if stick then corridor !held else None in
    stop s c
  in
  let play_press ~stop ~stick ~hold_ms ~cooldown_ms =
    let rec go t =
      if frame ~stop ~stick then true
      else if t >= hold_ms + cooldown_ms then false
      else
        let dt = min frame_ms (hold_ms + cooldown_ms - t) in
        if stick then held := !held + max 0 (min dt (hold_ms - t));
        clock := !clock +. float_of_int dt;
        go (t + dt)
    in
    go 0
  in
  let rec play ~stop = function
    | [] -> false
    | Wire.Wait { wait_ms } :: rest ->
        clock := !clock +. float_of_int wait_ms;
        play ~stop rest
    | Wire.Press { left_stick; hold_ms; cooldown_ms; _ } :: rest ->
        play_press ~stop
          ~stick:(Option.is_some left_stick)
          ~hold_ms ~cooldown_ms
        || play ~stop rest
  in
  let never _ _ = false in
  let submit cs = ignore (play ~stop:never cs : bool) in
  let unexpected what () = assert_failure ("unexpected " ^ what) in
  let steps : WT.game_steps =
    {
      read_screen = (fun () -> screen ~overworld:(overworld !held));
      read_position =
        (fun ~map:_ ~last:_ -> assert_failure "unexpected position read");
      read_map_position = (fun ~map:_ ~around:_ -> None);
      read_north_by_map = (fun () -> None);
      read_battle_slot = (fun () -> None);
      read_move_slot = (fun () -> None);
      read_next_pokemon_prompt = (fun () -> None);
      level_up =
        Sv_actions.Battle_level_up_steps.make
          ~read_screen:(fun () ->
            {
              scene = Not_shown;
              dialog = No_dialog;
              yes_no = false;
              choice = Not_shown;
              forget_cursor = None;
            })
          ~submit
          ~now:(fun () -> !clock)
          ~log:ignore;
      read_pokecenter_icons = (fun () -> []);
      read_fast_travel_icons = (fun () -> []);
      read_map_window = (fun () -> None);
      read_ride = (fun () -> None);
      read_orthworm = unexpected "Orthworm read";
      read_gym_icon = unexpected "Gym icon read";
      read_objective_marker = unexpected "objective marker read";
      read_wild_ball = unexpected "ball button read";
      read_talk_menu = unexpected "talk menu read";
      move_to_lead_card = unexpected "menu cursor";
      read_lead_fainted = unexpected "lead card read";
      last_flee = (fun () -> None);
      record_flee = ignore;
      minimap_unlocked = (fun () -> false);
      record_minimap_unlocked = ignore;
      submit;
      queue = submit;
      wait_until = ignore;
      race = (fun cs ~stop -> play ~stop:(fun s _ -> stop s) cs);
      race_battle = (fun _ ~stop:_ -> assert_failure "unexpected race_battle");
      race_meadow =
        (fun ?started:_
          ?follow:_
          ?keyframe:_
          ?corridor:_
          ?corridor_state:_
          ?stalled:_
          ?far_band:_
          ~ground:_
          _
          ~stop:_
        -> assert_failure "unexpected race_meadow");
      race_corridor = (fun cs ~stop -> play ~stop cs);
      on_land = (fun ~map:_ _ -> None);
      now = (fun () -> !clock);
      log = ignore;
    }
  in
  { steps; held = (fun () -> !held) }

let leg walk_ms : Sv_rules.Walk_args.leg = { angle_deg = heading_deg; walk_ms }

let walk ?(by = Sv_rules.Walk_args.On_foot) ?(max_ratio = 0.6) ~legs console =
  let w : Sv_rules.Walk_args.t =
    {
      Sv_rules.Walk_args.default with
      by;
      stay_centred = Some { max_ratio };
      path = Legs legs;
    }
  in
  WT.walk console.steps ~name:"w" ~from:(Sv_walk.Travel_change.Known by)
    ~ends_on_foot:false w
  |> Result.map (fun _ -> ())
  |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)

let ms = equal_to ~printer:string_of_int
let off_centre = is_error_and_holds (equal_to ~printer:Fun.id "off_centre")

(* 1 px further right every 100 ms held: past 0.6 x 18 = 10.8 px from
   1100 ms on. *)
let drifting held_ms = Some (band (float_of_int held_ms /. 100.))

let test_drift_fails _ =
  let console = fake_console drifting in
  assert_that (walk ~legs:[ leg 3000; leg 2000 ] console) off_centre;
  (* Reads 1100 and 1200 ms in are past the ratio: the hold stops there. *)
  assert_that (console.held ()) (ms 1200)

let test_drift_fails_riding _ =
  let console = fake_console drifting in
  assert_that (walk ~by:Ride ~legs:[ leg 3000 ] console) off_centre;
  assert_that (console.held ()) (ms 1200)

let test_centred_passes _ =
  let console = fake_console (fun _ -> Some (band (-4.))) in
  assert_that (walk ~legs:[ leg 3000; leg 2000 ] console) is_ok;
  assert_that (console.held ()) (ms 5000)

(* A lone read past the ratio (a reader's miss) is no drift. *)
let test_one_read_over_passes _ =
  let spike held_ms = Some (band (if held_ms = 1000 then 15. else 2.)) in
  let console = fake_console spike in
  assert_that (walk ~legs:[ leg 3000 ] console) is_ok;
  assert_that (console.held ()) (ms 3000)

(* Frames with no read between two reads past the ratio keep the row. *)
let test_no_read_keeps_the_row _ =
  let gappy held_ms =
    match held_ms with
    | 1000 | 1300 -> Some (band (-12.))
    | 1100 | 1200 -> None
    | _ -> Some (band 0.)
  in
  let console = fake_console gappy in
  assert_that (walk ~legs:[ leg 3000 ] console) off_centre;
  assert_that (console.held ()) (ms 1300)

(* A frame off the overworld (a battle's flash) does not count. *)
let test_off_overworld_not_counted _ =
  let console =
    fake_console
      ~overworld:(fun held_ms -> held_ms < 1000 || held_ms > 1100)
      (fun held_ms ->
        Some (band (if held_ms >= 1000 && held_ms <= 1100 then 15. else 0.)))
  in
  assert_that (walk ~legs:[ leg 3000 ] console) is_ok

let () =
  run_test_tt_main
    ("legs that stay centred"
    >::: [
           "a drift off the centre line fails off_centre" >:: test_drift_fails;
           "riding, a drift fails off_centre too" >:: test_drift_fails_riding;
           "a walk on the centre line holds every leg" >:: test_centred_passes;
           "one read past the ratio is not enough" >:: test_one_read_over_passes;
           "frames with no read keep the row" >:: test_no_read_keeps_the_row;
           "frames off the overworld do not count"
           >:: test_off_overworld_not_counted;
         ])

(* Sv_walk.Walk_and_talk: timed legs that end in an area change ("end":
   "area_change", Sv_walk.Area_change_hold), as SV 19.02's ride up the stairs
   into a tunnel: the fade starts 6.5 s into a 7.5 s leg, the load lasts 12 s.

   Fake: [fake_console] plays every press frame by frame (one frame per
   100 ms). The overworld shows (the minimap's N at heading 90) until
   [fade_at_ms] into the first stick press, then a black screen (nothing a
   reader knows) for [load_ms], then the overworld again; with [fade_at_ms]
   [None] it never goes. A [flicker_at_ms] loses the overworld for one frame
   (30 ms) only; each read of the screen is a fresh frame, 33 ms on. [held] lists, for each stick press, the ms the stick was held before
   the load and after it. *)

open OUnit2
open Matchers
module WT = Sv_walk.Walk_and_talk

type console = {
  steps : WT.game_steps;
  held_before_load : unit -> int;
  held_after_load : unit -> int;
}

(* The camera at 90 deg (east): a heading of 0 reads as a minimap locked
   north, which the turn unlocks through the map. *)
let heading_deg = 90.
let frame_ms = 33.

(* A reader's miss: one frame, shorter than a fresh read's wait. *)
let flicker_ms = 30.
let north_at_heading = Float.pi *. 1.5

let fake_console ?fade_at_ms ?flicker_at_ms ~load_ms () =
  let clock = ref 0. and started = ref None in
  let before = ref 0 and after = ref 0 in
  let since_start () =
    match !started with None -> 0. | Some t -> !clock -. t
  in
  let overworld () =
    let t = since_start () in
    let in_load =
      match fade_at_ms with
      | Some at -> t >= float_of_int at && t < float_of_int (at + load_ms)
      | None -> false
    in
    let flicker =
      match flicker_at_ms with
      | Some at -> t >= float_of_int at && t < float_of_int at +. flicker_ms
      | None -> false
    in
    not (in_load || flicker)
  in
  let load_over () =
    match fade_at_ms with
    | Some at -> since_start () >= float_of_int (at + load_ms)
    | None -> false
  in
  let screen () : WT.screen =
    let shown = overworld () in
    {
      WT.nothing with
      overworld = shown;
      north = (if shown then Some north_at_heading else None);
    }
  in
  let play_press ~stop ~stick ~hold_ms ~cooldown_ms =
    if stick && Option.is_none !started then started := Some !clock;
    let rec go t =
      if stop (screen ()) then true
      else if t >= hold_ms + cooldown_ms then false
      else
        let dt = min 100 (hold_ms + cooldown_ms - t) in
        let held = max 0 (min dt (hold_ms - t)) in
        if stick && overworld () then
          if load_over () then after := !after + held
          else before := !before + held;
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
  let submit cs = ignore (play ~stop:(fun _ -> false) cs : bool) in
  let unexpected what () = assert_failure ("unexpected " ^ what) in
  let steps : WT.game_steps =
    {
      read_screen =
        (fun () ->
          (* A fresh frame, a frame's time after the last. *)
          clock := !clock +. frame_ms;
          screen ());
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
      race = (fun cs ~stop -> play ~stop cs);
      race_battle = (fun cs ~stop:_ -> play ~stop:(fun _ -> false) cs);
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
      on_land = (fun ~map:_ _ -> None);
      race_corridor =
        (fun _ ~stop:_ -> assert_failure "unexpected race_corridor");
      now = (fun () -> !clock);
      log = ignore;
    }
  in
  {
    steps;
    held_before_load = (fun () -> !before);
    held_after_load = (fun () -> !after);
  }

let ride_up ?until ~legs console =
  let walk : Sv_rules.Walk_args.t =
    { Sv_rules.Walk_args.default with by = Ride; path = Legs legs; until }
  in
  WT.walk console.steps ~name:"w" ~from:(Sv_walk.Travel_change.Known Ride)
    ~ends_on_foot:false walk
  |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)

let leg walk_ms : Sv_rules.Walk_args.leg = { angle_deg = heading_deg; walk_ms }
let ms = equal_to ~printer:string_of_int

let tracked_printer = function
  | Sv_walk.Travel_change.Known t -> Sv_rules.Walk_args.travel_name t
  | Maybe_mounted -> "maybe mounted"

let test_released_at_the_fade _ =
  let console = fake_console ~fade_at_ms:6500 ~load_ms:12_000 () in
  assert_that
    (ride_up ~until:Area_change ~legs:[ leg 7500 ] console)
    (is_ok_and_holds (equal_to ~printer:tracked_printer Maybe_mounted));
  assert_that (console.held_before_load ()) (ms 6500);
  assert_that (console.held_after_load ()) (ms 0)

(* The legs after the one that faded are dropped too. *)
let test_later_legs_dropped _ =
  let console = fake_console ~fade_at_ms:6500 ~load_ms:12_000 () in
  assert_that
    (ride_up ~until:Area_change ~legs:[ leg 7500; leg 3000 ] console)
    (is_ok_and_holds (equal_to ~printer:tracked_printer Maybe_mounted));
  assert_that (console.held_after_load ()) (ms 0)

let test_no_fade_fails _ =
  let console = fake_console ~load_ms:12_000 () in
  assert_that
    (ride_up ~until:Area_change ~legs:[ leg 3000; leg 2000 ] console)
    (is_error_and_holds (equal_to ~printer:Fun.id "no_area_change"));
  assert_that (console.held_before_load ()) (ms 5000)

(* One frame with no overworld is the reader's miss: the hold goes on, and
   with no fade after it the walk fails. *)
let test_flicker_is_no_fade _ =
  let console = fake_console ~flicker_at_ms:2000 ~load_ms:12_000 () in
  assert_that
    (ride_up ~until:Area_change ~legs:[ leg 4000 ] console)
    (is_error_and_holds (equal_to ~printer:Fun.id "no_area_change"));
  assert_that (console.held_before_load ()) (ms 4000)

(* Today's legs with no end: the hold left after a load resumes, as after a
   wild battle (the walk past the tunnel's exit this end is for). *)
let test_no_end_resumes_after_the_load _ =
  let console = fake_console ~fade_at_ms:6500 ~load_ms:12_000 () in
  assert_that
    (ride_up ~legs:[ leg 7500 ] console)
    (is_ok_and_holds (equal_to ~printer:tracked_printer (Known Ride)));
  assert_that (console.held_after_load ()) (ms 1000)

let () =
  run_test_tt_main
    ("legs that end in an area change"
    >::: [
           "the stick is let go at the fade, nothing held after the load"
           >:: test_released_at_the_fade;
           "the legs after the fade are dropped" >:: test_later_legs_dropped;
           "legs that run out with no fade fail no_area_change"
           >:: test_no_fade_fails;
           "a one-frame loss of the overworld is no fade"
           >:: test_flicker_is_no_fade;
           "with no end, the hold resumes after the load"
           >:: test_no_end_resumes_after_the_load;
         ])

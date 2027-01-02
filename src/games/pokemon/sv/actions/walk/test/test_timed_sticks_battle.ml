(* Sv_walk.Walk_and_talk: a walk's timed sticks that a wild battle cuts into.
   With the walk's [wild_move], the battle's action menu stops the piece: the
   battle is fought with that move, the camera is turned back to the heading
   read just before the cut, and only the moves left are sent, the cut move
   split where the overworld went. With no [wild_move] (the Snow Slope Run)
   the piece goes out in one batch and nothing watches it. With
   [dodge_pokemon] the wild Pokémon in view turn the sticks.

   Fakes: [fake_console] plays every stick press frame by frame (one frame per
   100 ms). In the overworld the minimap's N shows the camera's heading, which
   a right-stick tilt turns as the console does (about 1 deg per 64 ms at tilt
   0.117). [battle_after_ms] into the first stick press, a wild battle starts:
   the camera swings to 200 deg, 2000 ms of intro show no menu, then each
   batch submitted shows the battle's next screen (the menu, the moves, a
   line, then the overworld for good; [battle_frames] scripts another end).
   [pokemon t] are the wild Pokémon in view at daemon time [t].
   Stick presses sent while the battle shows are lost; [played] holds each left
   stick move the overworld saw and for how long. *)

open OUnit2
open Matchers
module WT = Sv_walk.Walk_and_talk

let dark_overhead_probe =
  let full_overhead : Wire.Blob_find.blob =
    {
      filter = 0;
      x = 0.;
      y = 0.;
      w = 1920.;
      h = 180.;
      fill = 1.;
      stray = None;
      score = None;
      overlap = None;
      ground = None;
    }
  in
  ("sv.floor_underfoot.overhead", Wire.Find { blobs = [ full_overhead ] })

let measured_at ?(dark_overhead = false) t_ms : Effects.measurements =
  {
    seq = 0;
    t_ms;
    probes = (if dark_overhead then [ dark_overhead_probe ] else []);
  }

type frame = {
  overworld : bool;
  dialog : Sv_readers.Dialog_box.t;
  grey_box : bool;
  dark_overhead : bool;
  slot : int option;
  move : int option;
}

let blank =
  {
    overworld = false;
    dialog = No_dialog;
    grey_box = false;
    dark_overhead = false;
    slot = None;
    move = None;
  }

let menu slot = { blank with slot = Some slot }

(* The fight of Walk_wild_battle's one-turn win: Fight, the move, the win's
   line, then the overworld. *)
let fight_frames =
  [
    menu 1;
    menu 0;
    { blank with move = Some 0 };
    blank;
    { blank with dialog = Finished };
    { blank with overworld = true };
  ]

(* A flee that works: the menu on Run, then the overworld. *)
let flee_frames = [ menu 3; blank; { blank with overworld = true } ]

(* No battle: a talk's dialog over the overworld, which stays. *)
let talk_frames = [ { blank with overworld = true; dialog = Finished } ]

type phase = Walking | Intro of float | Fighting of frame list

let intro_ms = 2000.

let north_of_heading deg =
  let d = Float.rem (360. -. deg) 360. in
  let d = if d < 0. then d +. 360. else d in
  d /. 360. *. 2. *. Float.pi

let heading_of_north = Sv_walk.Camera_turn.heading_of_north_angle

(* The console's camera: about 1 deg per 64 ms at tilt 0.117, anticlockwise
   (the N's angle growing) for a tilt left. *)
let turn_rad ~tilt ~ms =
  let deg = Float.abs tilt /. 0.117 /. 64. *. float_of_int ms in
  let rad = deg /. 360. *. 2. *. Float.pi in
  if tilt < 0. then rad else -.rad

let tilt = function
  | Some (s : Wire.stick) -> (s :> float * float)
  | None -> (0., 0.)

type console = {
  steps : WT.game_steps;
  played : unit -> ((float * float) * int) list;
  submitted : unit -> Wire.command list list;
  battle_races : unit -> int;
  resumed_at : unit -> float option;
      (** The camera's heading when a stick move first played after the battle.
      *)
  lines : unit -> string list;
}

let level_screen (f : frame) : Sv_actions.Battle_level_up_steps.screen =
  {
    scene = Not_shown;
    dialog = f.dialog;
    yes_no = false;
    choice = Not_shown;
    forget_cursor = None;
  }

let seen (walk : Sv_dodging.Frame_listener.walk) ~t_ms pokemon :
    Sv_avoid.Seen_on_run.t =
  let tilt =
    Sv_place.Walk_estimate.(
      tilt !(walk.estimate) ~t_ms:(shown_ms !(walk.estimate) t_ms))
  in
  {
    things = Some (Sv_walk_live.Picture_on_ground.things ~tilt ~pokemon ());
    ground = None;
    ground_motion = Sv_avoid.Visual_stall.unread;
  }

let fake_console ?(intro_ms = intro_ms) ?(battle_frames = fight_frames)
    ?(pokemon = fun _ -> []) ~start_deg ~battle_after_ms () =
  let clock = ref 0. and angle = ref (north_of_heading start_deg) in
  let phase = ref Walking and battle_at = ref None and fought = ref false in
  let played = ref [] and resumed_at = ref None and lines = ref [] in
  let submitted = ref [] and battle_races = ref 0 in
  let frame () =
    match !phase with
    | Walking -> { blank with overworld = true }
    | Intro _ -> blank
    | Fighting frames -> List.hd frames
  in
  let screen () : WT.screen =
    let f = frame () in
    {
      WT.nothing with
      overworld = f.overworld;
      dialog = f.dialog;
      grey_box = f.grey_box;
      north = (if f.overworld then Some !angle else None);
    }
  in
  let start_battle () =
    match !battle_at with
    | Some at when !phase = Walking && (not !fought) && !clock >= at ->
        fought := true;
        angle := north_of_heading 200.;
        phase := Intro (!clock +. intro_ms)
    | _ -> (
        match !phase with
        | Intro until when !clock >= until -> phase := Fighting battle_frames
        | _ -> ())
  in
  let next_frame () =
    match !phase with
    | Fighting (_ :: (_ :: _ as rest)) -> phase := Fighting rest
    | _ -> ()
  in
  let record ~after_battle ~heading left ms =
    if ms > 0 then (
      if after_battle && Option.is_none !resumed_at then
        resumed_at := Some heading;
      played := !played @ [ (left, ms) ])
  in
  (* One press, frame by frame; [true] when [stop] ended it. Only the hold
     the overworld saw is played. *)
  let play_press ~stop ~left_stick ~right_stick ~hold_ms ~cooldown_ms =
    let rx, _ = tilt right_stick and left = tilt left_stick in
    let on_overworld () = (frame ()).overworld in
    let played_ms = ref 0 in
    let after_battle = !fought and heading = heading_of_north !angle in
    let finish stopped =
      if Option.is_some left_stick then
        record ~after_battle ~heading left !played_ms;
      stopped
    in
    let rec go t =
      start_battle ();
      if stop (screen ()) then finish true
      else if t >= hold_ms + cooldown_ms then finish false
      else
        let dt = min 100 (hold_ms + cooldown_ms - t) in
        let held = max 0 (min dt (hold_ms - t)) in
        if on_overworld () then (
          played_ms := !played_ms + held;
          angle := !angle +. turn_rad ~tilt:rx ~ms:held);
        clock := !clock +. float_of_int dt;
        go (t + dt)
    in
    go 0
  in
  let rec play ~stop = function
    | [] -> false
    | Wire.Wait { wait_ms } :: rest ->
        play_press ~stop ~left_stick:None ~right_stick:None ~hold_ms:0
          ~cooldown_ms:wait_ms
        || play ~stop rest
    | Wire.Press { left_stick; right_stick; hold_ms; cooldown_ms; _ } :: rest ->
        if Option.is_some left_stick && Option.is_none !battle_at then
          battle_at := Some (!clock +. float_of_int battle_after_ms);
        play_press ~stop ~left_stick ~right_stick ~hold_ms ~cooldown_ms
        || play ~stop rest
  in
  let submit cs =
    submitted := !submitted @ [ cs ];
    let fighting =
      match !phase with Fighting _ -> true | Walking | Intro _ -> false
    in
    ignore (play ~stop:(fun _ -> false) cs : bool);
    if fighting then next_frame ()
  in
  let log l = lines := l :: !lines in
  let unexpected what () = assert_failure ("unexpected " ^ what) in
  let steps : WT.game_steps =
    {
      read_screen = screen;
      read_position =
        (fun ~map:_ ~last:_ -> assert_failure "unexpected position read");
      read_map_position = (fun ~map:_ ~around:_ -> None);
      read_north_by_map = (fun () -> None);
      read_battle_slot = (fun () -> (frame ()).slot);
      read_move_slot = (fun () -> (frame ()).move);
      read_next_pokemon_prompt = (fun () -> None);
      level_up =
        Sv_actions.Battle_level_up_steps.make
          ~read_screen:(fun () -> level_screen (frame ()))
          ~submit
          ~now:(fun () -> !clock)
          ~log;
      read_pokecenter_icons = (fun () -> Some []);
      read_fast_travel_icons = (fun () -> Some []);
      read_map_window = (fun () -> None);
      read_ride = (fun () -> None);
      read_orthworm = unexpected "Orthworm read";
      read_gym_icon = unexpected "Gym icon read";
      read_objective_marker = unexpected "objective marker read";
      read_wild_ball = unexpected "ball button read";
      read_talk_menu = unexpected "talk menu read";
      move_to_lead_card = unexpected "menu cursor";
      read_lead_card = unexpected "lead card read";
      last_flee = (fun () -> None);
      record_flee = ignore;
      minimap_unlocked = (fun () -> false);
      record_minimap_unlocked = ignore;
      delays = Sv_motion.Loop_delays.on_console;
      submit;
      queue = submit;
      wait_until = ignore;
      race = (fun cs ~stop -> play ~stop cs);
      race_battle =
        (fun cs ~stop ->
          incr battle_races;
          play cs ~stop:(fun screen ->
              stop
                {
                  screen;
                  measured = measured_at !clock;
                  battle_slot = (frame ()).slot;
                }));
      race_dodging =
        (fun cs ~walk ~probes:_ ~started ~stop ~keep:_ ->
          started !clock;
          play cs ~stop:(fun screen ->
              let f = frame () in
              stop
                {
                  screen;
                  measured = measured_at ~dark_overhead:f.dark_overhead !clock;
                  battle_slot = f.slot;
                }
                (seen walk ~t_ms:!clock (pokemon !clock))));
      on_land = (fun ~map:_ _ -> None);
      with_way = (fun ~route:_ _ -> assert_failure "unexpected with_way");
      race_corridor =
        (fun _ ~stop:_ -> assert_failure "unexpected race_corridor");
      now = (fun () -> !clock);
      log;
    }
  in
  {
    steps;
    played = (fun () -> !played);
    submitted = (fun () -> !submitted);
    battle_races = (fun () -> !battle_races);
    resumed_at = (fun () -> !resumed_at);
    lines = (fun () -> List.rev !lines);
  }

let move ?(right = (0., 0.)) x y hold_ms : Sv_rules.Walk_args.stick_move =
  { x; y; right_stick = right; hold_ms; jump = false; dash = false }

(* Forward 1000 ms turning the camera left (90 to about 57 deg), right
   2000 ms, forward 1500 ms; the battle starts 1500 ms in, 500 ms into the
   move right. *)
let piece =
  [ move ~right:(-0.25, 0.) 0. 1. 1000; move 1. 0. 2000; move 0. 1. 1500 ]

let heading_before_cut = 90. -. (0.25 /. 0.117 /. 64. *. 1000.)

let walk_piece ?(wild = Sv_rules.Walk_args.Fight (Some 0))
    ?(by = Sv_rules.Walk_args.On_foot) ?(dodge_pokemon = false)
    ?(no_dialog = false) ?(moves = piece) console =
  let walk : Sv_rules.Walk_args.t =
    {
      Sv_rules.Walk_args.default with
      by;
      wild;
      dodge_pokemon;
      no_dialog;
      path = Timed_sticks moves;
    }
  in
  WT.walk console.steps ~name:"w" ~from:(Sv_walk.Travel_change.Known by)
    ~ends_on_foot:false walk
  |> Result.map ignore
  |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)

let played_printer = [%show: ((float * float) * int) list]

let test_moves_after_the_cut_are_sent _ =
  let console = fake_console ~start_deg:90. ~battle_after_ms:1500 () in
  assert_that (walk_piece console) (is_ok_and_holds (equal_to ()));
  assert_that (console.played ())
    (equal_to ~printer:played_printer
       [ ((0., 1.), 1000); ((1., 0.), 500); ((1., 0.), 1500); ((0., 1.), 1500) ]);
  let total = List.fold_left (fun a (_, ms) -> a + ms) 0 (console.played ()) in
  assert_that total (equal_to ~printer:string_of_int 4500)

let test_battle_fought_with_the_walks_move _ =
  let console = fake_console ~start_deg:90. ~battle_after_ms:1500 () in
  ignore (walk_piece console);
  assert_that
    (List.mem "SV w: won wild battle in 1 turn(s); back in the overworld."
       (console.lines ()))
    (equal_to ~printer:string_of_bool true)

let turned_back_before_the_rest console =
  match console.resumed_at () with
  | None -> assert_failure "no stick move played after the battle"
  | Some deg ->
      assert_that
        (Float.abs (deg -. heading_before_cut))
        (lt
           (module struct
             type t = float

             let compare = Float.compare
             let show = string_of_float
           end)
           1.)

let test_camera_turned_back_before_the_rest _ =
  let console = fake_console ~start_deg:90. ~battle_after_ms:1500 () in
  ignore (walk_piece console);
  turned_back_before_the_rest console

let test_a_dodging_walk_turns_it_back_too _ =
  let console =
    fake_console ~battle_frames:flee_frames ~start_deg:90. ~battle_after_ms:1500
      ()
  in
  assert_that (walk_piece ~wild:Flee console) (is_ok_and_holds (equal_to ()));
  turned_back_before_the_rest console

(* The Snow Slope Run's case: no [wild_move], so a battle menu that shows
   mid-piece stops nothing; the piece goes out as one batch. *)
let test_no_wild_move_sends_one_batch _ =
  let console = fake_console ~start_deg:90. ~battle_after_ms:1500 () in
  assert_that
    (walk_piece ~wild:(Fight None) console)
    (is_ok_and_holds (equal_to ()));
  let piece_batch =
    Result.get_ok
      (Sv_actions.Story_input.stick_move_presses ~release_ms:0 piece)
  in
  assert_that
    (console.submitted () = [ piece_batch ])
    (equal_to ~printer:string_of_bool true);
  assert_that (console.battle_races ()) (equal_to ~printer:string_of_int 0);
  assert_that (console.lines ()) (equal_to ~printer:[%show: string list] [])

(* A Pokémon whose feet show dead ahead, about 2.3 s off, in view for the first
   second. *)
let ahead_at_first t : Sv_readers.Overworld_pokemon.sighting list =
  if t <= 1000. then [ { x = 940.; y = 440.; w = 40.; h = 60.; grass = 0.8 } ]
  else []

let no_battle_ms = 1_000_000

let forward_past_a_pokemon ?by ~dodge_pokemon () =
  let console =
    fake_console ~pokemon:ahead_at_first ~start_deg:90.
      ~battle_after_ms:no_battle_ms ()
  in
  assert_that
    (walk_piece ?by ~wild:Flee_and_go ~dodge_pokemon
       ~moves:[ move 0. 1. 4000 ]
       console)
    (is_ok_and_holds (equal_to ()));
  console

let turned_off_the_line console =
  List.exists (fun ((x, _), _) -> Float.abs x > 0.1) (console.played ())

let turns_the_sticks ?by ~dodge_pokemon _ =
  let console = forward_past_a_pokemon ?by ~dodge_pokemon () in
  assert_that
    (turned_off_the_line console)
    (equal_to ~printer:string_of_bool true);
  assert_that (console.battle_races ()) (equal_to ~printer:string_of_int 0)

let test_a_ride_runs_over_what_it_meets _ =
  let console = forward_past_a_pokemon ~by:Ride ~dodge_pokemon:false () in
  assert_that (console.played ())
    (equal_to ~printer:played_printer [ ((0., 1.), 4000) ])

let test_the_push_dodges_as_the_walk_does _ =
  let console = fake_console ~start_deg:90. ~battle_after_ms:no_battle_ms () in
  let dodging by wild =
    Sv_walk.Timed_sticks_walk.push_dodging console.steps ~name:"w" ~by
      ~until:None ~wild
    |> Option.is_some
  in
  let is want = equal_to ~printer:string_of_bool want in
  assert_that (dodging On_foot Flee_and_go) (is true);
  assert_that (dodging Ride Flee_and_go) (is false);
  assert_that (dodging On_foot (Fight (Some 0))) (is false)

let test_dodge_goes_on_after_a_fled_battle _ =
  let console =
    fake_console ~intro_ms:4900. ~battle_frames:flee_frames ~start_deg:90.
      ~battle_after_ms:1500 ()
  in
  assert_that
    (walk_piece ~wild:Flee_and_go ~dodge_pokemon:true
       ~moves:[ move 0. 1. 4000 ]
       console)
    (is_ok_and_holds (equal_to ()));
  (* Counted from the last picture of the overworld, 100 ms before the cut. *)
  assert_that (console.played ())
    (equal_to ~printer:played_printer [ ((0., 1.), 1500); ((0., 1.), 2600) ])

let dodge_into_a_talk ~no_dialog =
  fake_console ~battle_frames:talk_frames ~start_deg:90. ~battle_after_ms:1500
    ()
  |> walk_piece ~wild:Flee_and_go ~dodge_pokemon:true ~no_dialog

let test_talk_ends_a_dodge _ =
  assert_that
    (dodge_into_a_talk ~no_dialog:false)
    (is_ok_and_holds (equal_to ()))

let test_no_dialog_fails_a_dodge_on_a_talk _ =
  assert_that
    (dodge_into_a_talk ~no_dialog:true)
    (is_error_and_holds (equal_to ~printer:Fun.id "unexpected_dialog"))

(* Sv_walk.Timed_sticks alone. Fake: [cut_by_talk] cuts the first batch at
   500 ms, and the screen after the cut is a talk ([Talk_started]); a failure
   is its code alone. *)
let cut_by_talk () : Sv_walk.Timed_sticks.game_steps =
  {
    race_until_battle =
      (fun _ -> Some { Sv_walk.Timed_sticks.at_ms = 500.; heading_deg = None });
    check_interrupt = (fun () -> Ok Sv_actions.Walk_interrupt.Talk_started);
    face_heading = None;
    now = (fun () -> 0.);
    failed = (fun code detail -> Engine_run.Failure.cause code detail);
    log = ignore;
  }

let code (c : Engine_run.Failure.cause) = c.code

let test_talk_ends_the_moves _ =
  assert_that
    (Sv_walk.Timed_sticks.play (cut_by_talk ()) piece)
    (is_ok_and_holds (equal_to ()))

let test_no_dialog_fails_on_a_talk _ =
  assert_that
    (Sv_walk.Timed_sticks.play ~no_dialog:true (cut_by_talk ()) piece)
    (is_error_and_holds (field code (equal_to "unexpected_dialog")))

(* A stick with an axis past 1 fails the walk and is not sent, whichever way its
   sticks are played. *)
let refused_code path wild =
  let console = fake_console ~start_deg:90. ~battle_after_ms:1500 () in
  let walk = { Sv_rules.Walk_args.default with wild; path } in
  let res =
    WT.walk console.steps ~name:"w" ~from:(Sv_walk.Travel_change.Known On_foot)
      ~ends_on_foot:false walk
    |> Result.map ignore
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  assert_that (console.played ()) is_empty;
  res

let test_a_refused_stick_fails_the_walk _ =
  let sticks = [ move 1.2 1. 1000 ] in
  let refused = is_error_and_holds (equal_to ~printer:Fun.id "stick_refused") in
  assert_that (refused_code (Timed_sticks sticks) (Fight (Some 0))) refused;
  assert_that (refused_code (Timed_sticks sticks) (Fight None)) refused;
  assert_that (refused_code (Sticks sticks) (Fight None)) refused

let test_black_screen_separation_dialog_fails_as_fell _ =
  let separation = [ { blank with dialog = Finished; dark_overhead = true } ] in
  let console =
    fake_console ~intro_ms:0. ~battle_frames:separation ~start_deg:90.
      ~battle_after_ms:500 ()
  in
  assert_that
    (walk_piece ~wild:Flee console)
    (is_error_and_holds (equal_to ~printer:Fun.id "fell"))

let test_fade_to_black_printing_does_not_fail_as_fell _ =
  let fade_then_flee =
    { blank with dialog = Printing; dark_overhead = true } :: flee_frames
  in
  let console =
    fake_console ~intro_ms:0. ~battle_frames:fade_then_flee ~start_deg:90.
      ~battle_after_ms:500 ()
  in
  (* Printing teal on black must not trip [fell] (a battle fade reads Printing). *)
  let res = walk_piece ~wild:Flee ~moves:[ move 0. 1. 1200 ] console in
  assert_that res (is_ok_and_holds (equal_to ()))

let test_grey_box_on_dark_screen_is_talk_not_fell _ =
  let dark_talk =
    [ { blank with dialog = Finished; grey_box = true; dark_overhead = true } ]
  in
  let console =
    fake_console ~intro_ms:0. ~battle_frames:dark_talk ~start_deg:90.
      ~battle_after_ms:500 ()
  in
  assert_that (walk_piece ~wild:Flee console) (is_ok_and_holds (equal_to ()))

let () =
  run_test_tt_main
    ("timed sticks over a wild battle"
    >::: [
           "a dodging walk that flees turns it back too"
           >:: test_a_dodging_walk_turns_it_back_too;
           "a ride with flee_and_go alone runs over what it meets"
           >:: test_a_ride_runs_over_what_it_meets;
           "a ride with dodge_pokemon turns its sticks"
           >:: turns_the_sticks ~by:Ride ~dodge_pokemon:true;
           "the push to a talk dodges where the walk does"
           >:: test_the_push_dodges_as_the_walk_does;
           "with no wild_move the piece is one batch, unwatched"
           >:: test_no_wild_move_sends_one_batch;
           "the moves after the cut are sent, the cut move split"
           >:: test_moves_after_the_cut_are_sent;
           "the battle is fought with the walk's move"
           >:: test_battle_fought_with_the_walks_move;
           "the camera is turned back to the heading before the cut"
           >:: test_camera_turned_back_before_the_rest;
           "with dodge_pokemon a Pokémon ahead turns the sticks"
           >:: turns_the_sticks ~dodge_pokemon:true;
           "with flee_and_go alone it does too"
           >:: turns_the_sticks ~dodge_pokemon:false;
           "a dodging walk plays the moves left after a fled battle"
           >:: test_dodge_goes_on_after_a_fled_battle;
           "a talk that cuts a dodging walk ends it" >:: test_talk_ends_a_dodge;
           "with no_dialog it fails the walk"
           >:: test_no_dialog_fails_a_dodge_on_a_talk;
           "a talk that cuts the moves ends them" >:: test_talk_ends_the_moves;
           "with no_dialog a talk that cuts the moves fails them"
           >:: test_no_dialog_fails_on_a_talk;
           "a stick with an axis past 1 fails the walk, however it is played"
           >:: test_a_refused_stick_fails_the_walk;
           "black-screen separation dialog fails as fell"
           >:: test_black_screen_separation_dialog_fails_as_fell;
           "fade-to-black printing does not fail as fell"
           >:: test_fade_to_black_printing_does_not_fail_as_fell;
           "grey box on dark screen is talk not fell"
           >:: test_grey_box_on_dark_screen_is_talk_not_fell;
         ])

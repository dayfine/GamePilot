(* Sv_walk.Dodge_sticks: recorded sticks turned around a sighted Pokémon and
   back, and gone on with after a battle. The fake game plays each batch frame
   by frame against a scripted overworld. *)
open OUnit2
open Matchers
module Dodge_sticks = Sv_walk.Dodge_sticks
module Walk = Sv_rules.Walk_args

let forward ms : Walk.stick_move =
  {
    x = 0.;
    y = 1.;
    right_stick = (0., 0.);
    hold_ms = ms;
    jump = false;
    dash = false;
  }

let frame_ms = 100.

(* A Pokémon whose feet show at this pixel: dead ahead, about 2.3 s off. *)
let ahead : Sv_readers.Overworld_pokemon.sighting =
  { x = 940.; y = 440.; w = 40.; h = 60.; grass = 0.8 }

(* A batch: its first press's left stick, how long it would run, and when it was
   sent. *)
type sent = { stick_x : float; stick_y : float; ms : int; at : float }

let batch_ms cs =
  List.fold_left
    (fun a (c : Wire.command) ->
      match c with Press { hold_ms; _ } -> a + hold_ms | _ -> a)
    0 cs

let pair = function
  | Some s -> (s : Wire.stick :> float * float)
  | None -> (0., 0.)

let first_stick cs =
  match (cs : Wire.command list) with
  | Press { left_stick; _ } :: _ -> pair left_stick
  | _ -> (0., 0.)

(* A "!" whose bar's centre is [x] pixels across the frame. *)
let mark_at x : Sv_readers.Alert_mark.mark =
  { x = x -. 8.; y = 300.; w = 16.; h = 60.; solid = 0.8; ring = 0.8 }

(* [seen t], [marks t] and [curious t] are the Pokémon, the "!" and the "?"
   that show at daemon time [t]; [battle_at] the time the battle menu comes up,
   once; [interrupts] a scripted sequence of (time, interrupt) stops. *)
let fake ?battle_at ?(interrupts = []) ?(marks = fun _ -> [])
    ?(curious = fun _ -> []) ?(walkable_ground = fun _ -> None) ?(setup_ms = 0.)
    ~seen () =
  let clock = ref 0. in
  let sent = ref [] in
  let pending =
    ref
      (match battle_at with
      | Some at -> (at, Sv_actions.Walk_interrupt.Battle_over) :: interrupts
      | None -> interrupts)
  in
  let next_intr = ref Sv_actions.Walk_interrupt.Battle_over in
  let lines = ref [] in
  let race cs ~started ~turn =
    let total = float_of_int (batch_ms cs) in
    (* [setup_ms]: the race's probes take that long to set up before the
       batch goes out. *)
    clock := !clock +. setup_ms;
    let start = !clock in
    started start;
    let stick_x, stick_y = first_stick cs in
    sent := { stick_x; stick_y; ms = batch_ms cs; at = start } :: !sent;
    let rec frames () =
      if !clock -. start >= total then None
      else (
        clock := !clock +. frame_ms;
        match !pending with
        | (at, intr) :: rest when !clock >= at ->
            pending := rest;
            next_intr := intr;
            Some (Dodge_sticks.Battle { at_ms = !clock; heading_deg = None })
        | _ ->
            let seen : Dodge_sticks.seen =
              {
                pokemon = seen !clock;
                marks = marks !clock;
                curious = curious !clock;
                rocks = [];
                walkable_ground = walkable_ground !clock;
              }
            in
            if turn ~t_ms:!clock seen then Some (Dodge_sticks.Turn !clock)
            else frames ())
    in
    frames ()
  in
  let steps : Dodge_sticks.game_steps =
    {
      race;
      check_interrupt = (fun () -> Ok !next_intr);
      now = (fun () -> !clock);
      failed =
        (fun code detail ->
          { Engine_run.Failure.code; detail; repeats = false });
      log = (fun l -> lines := l :: !lines);
    }
  in
  (steps, (fun () -> List.rev !sent), fun () -> List.rev !lines)

let total sent = List.fold_left (fun a s -> a + s.ms) 0 sent

let nothing_in_view _ =
  let steps, sent, _ = fake ~seen:(fun _ -> []) () in
  assert_bool "played" (Result.is_ok (Dodge_sticks.play steps [ forward 3000 ]));
  assert_that (List.length (sent ())) (equal_to ~printer:string_of_int 1);
  assert_that (List.hd (sent ())).stick_x (equal_to ~printer:string_of_float 0.)

let turns_away_and_back _ =
  (* In view for the first second, then passed. *)
  let seen t = if t <= 1000. then [ ahead ] else [] in
  let steps, sent, lines = fake ~seen () in
  assert_bool "played" (Result.is_ok (Dodge_sticks.play steps [ forward 6000 ]));
  let xs = List.map (fun s -> s.stick_x) (sent ()) in
  assert_bool "a batch turned left" (List.exists (fun x -> x < -0.3) xs);
  (* Back by heading for the line's point 3 s on: a slight turn. *)
  assert_bool "a batch turned right, back to the line"
    (List.exists (fun x -> x > 0.05) xs);
  assert_that
    (List.nth xs (List.length xs - 1))
    (equal_to ~printer:string_of_float 0.);
  assert_bool "the turns are logged" (List.length (lines ()) >= 2)

let no_flutter _ =
  (* A sighting that shows on every other frame. *)
  let seen t =
    if int_of_float (t /. frame_ms) mod 2 = 0 then [ ahead ] else []
  in
  let steps, sent, _ = fake ~seen () in
  assert_bool "played" (Result.is_ok (Dodge_sticks.play steps [ forward 3000 ]));
  let rec gaps = function
    | a :: (b :: _ as rest) -> (b.at -. a.at) :: gaps rest
    | _ -> []
  in
  assert_bool "no turn held shorter than the least"
    (List.for_all (fun gap -> gap >= 300.) (gaps (sent ())))

let goes_on_after_a_battle _ =
  let steps, sent, lines = fake ~battle_at:1000. ~seen:(fun _ -> []) () in
  assert_bool "played" (Result.is_ok (Dodge_sticks.play steps [ forward 3000 ]));
  assert_that
    (List.map (fun s -> s.ms) (sent ()))
    (equal_to
       ~printer:(fun l -> String.concat "," (List.map string_of_int l))
       [ 3000; 2000 ]);
  assert_bool "said so"
    (List.exists
       (fun l ->
         l = "Pokémon dodging: going on after a wild battle, 2000 ms left.")
       (lines ()))

let time_is_kept _ =
  let seen t = if t <= 1000. then [ ahead ] else [] in
  let steps, sent, _ = fake ~seen () in
  ignore (Dodge_sticks.play steps [ forward 2000; forward 4000 ]);
  (* Each batch is the whole rest; the last one runs out. *)
  assert_bool "batches shrink"
    (let ms = List.map (fun s -> s.ms) (sent ()) in
     ms = List.sort (fun a b -> compare b a) ms && total (sent ()) >= 6000)

(* Probes that take 5 s to set up before each batch goes out: the time spent
   there sends no sticks, so the walk still plays its whole recording, and
   every batch's first frame comes within 200 ms of its sticks. *)
let slow_probe_setup_keeps_the_sticks _ =
  let seen t = if t >= 5500. && t <= 6500. then [ ahead ] else [] in
  let steps, sent, lines = fake ~setup_ms:5000. ~seen () in
  assert_bool "played" (Result.is_ok (Dodge_sticks.play steps [ forward 6000 ]));
  let batches = sent () in
  assert_bool "turned" (List.length batches >= 2);
  assert_that (List.hd batches).ms (equal_to ~printer:string_of_int 6000);
  let ran =
    List.fold_left
      (fun (a, prev) s ->
        match prev with
        | Some p -> (a +. (s.at -. 5000. -. p.at), Some s)
        | None -> (a, Some s))
      (0., None) batches
    |> fst
  in
  let last = List.nth batches (List.length batches - 1) in
  assert_bool "the whole recording is played"
    (int_of_float ran + last.ms >= 6000 - int_of_float frame_ms);
  (* The Pokémon shows 0.5 s after the sticks go out and the turn comes 2 s
     in: 4 s of the recording left. Counted from before the setup, none. *)
  let left l =
    match String.split_on_char ',' l with
    | _ :: rest :: _ -> Scanf.sscanf_opt rest " %d ms left" Fun.id
    | _ -> None
  in
  match List.filter_map left (lines ()) with
  | first :: _ ->
      assert_bool "the first turn's clock starts with the sticks" (first >= 3500)
  | [] -> assert_failure "no turn logged"

(* A "!" a little right of the way ahead from 1.0 s to 1.6 s: the stick goes
   hard left on the second frame that shows it, stays there about 2 s after the
   mark is gone, then comes back to the line. *)
let runs_from_a_mark _ =
  let marks t = if t >= 1000. && t <= 1600. then [ mark_at 1100. ] else [] in
  let steps, sent, lines = fake ~marks ~seen:(fun _ -> []) () in
  assert_bool "played" (Result.is_ok (Dodge_sticks.play steps [ forward 8000 ]));
  let batches = sent () in
  (match batches with
  | first :: fled :: _ ->
      assert_that first.ms (equal_to ~printer:string_of_int 8000);
      assert_bool "left, clearing the mark" (fled.stick_x < -0.25);
      assert_bool "held after the mark" (fled.ms >= 6000)
  | _ -> assert_failure "no turn");
  assert_bool "back toward the line afterwards"
    (List.exists (fun s -> s.stick_x > 0.) batches);
  assert_bool "said so"
    (List.exists
       (fun l -> List.mem "noticed" (String.split_on_char ' ' l))
       (lines ()))

(* A mark that shows on one frame only is nothing: the walk runs on. *)
let one_frame_of_a_mark_is_run_through _ =
  let marks t = if t = 1000. then [ mark_at 1100. ] else [] in
  let steps, sent, _ = fake ~marks ~seen:(fun _ -> []) () in
  assert_bool "played" (Result.is_ok (Dodge_sticks.play steps [ forward 4000 ]));
  assert_that (List.length (sent ())) (equal_to ~printer:string_of_int 1)

(* A "?" whose hook's centre is [x] pixels across the frame. *)
let question_at x : Sv_readers.Curious_mark.mark =
  { x = x -. 12.; y = 300.; w = 24.; h = 40.; solid = 0.4; ring = 0.6 }

(* A ground "?" a little right of the way ahead from 1.0 s to 1.3 s: the walk
   gives a gentle left sidestep (<= 22 deg), then comes back to the line. *)
let keeps_away_from_a_question_mark _ =
  let curious t =
    if t >= 1000. && t <= 1300. then [ question_at 1100. ] else []
  in
  let steps, sent, _ = fake ~curious ~seen:(fun _ -> []) () in
  assert_bool "played" (Result.is_ok (Dodge_sticks.play steps [ forward 8000 ]));
  let batches = sent () in
  (match batches with
  | first :: away :: _ ->
      assert_that first.ms (equal_to ~printer:string_of_int 8000);
      assert_that
        (away.stick_x < -0.2 && away.stick_x > -0.45)
        (equal_to ~printer:string_of_bool true);
      assert_bool "at the first frame of the mark" (away.at <= 1000.);
      assert_bool "the rest sent turned" (away.ms >= 6000)
  | _ -> assert_failure "no turn");
  assert_bool "back toward the line afterwards"
    (List.exists (fun s -> s.stick_x > 0.) batches)

(* A "?" far to the left edge or high overhead (flying Pokémon, y < 200) is
   passed straight without swerving off the path. *)
let ignores_side_and_airborne_question_marks _ =
  let side t = if t >= 1000. && t <= 1300. then [ question_at 40. ] else [] in
  let steps_s, sent_s, _ = fake ~curious:side ~seen:(fun _ -> []) () in
  assert_that
    (Result.is_ok (Dodge_sticks.play steps_s [ forward 4000 ]))
    (equal_to ~printer:string_of_bool true);
  assert_that (List.length (sent_s ())) (equal_to ~printer:string_of_int 1);
  let flying t =
    if t >= 1000. && t <= 1300. then [ { (question_at 1050.) with y = 90. } ]
    else []
  in
  let steps_f, sent_f, _ = fake ~curious:flying ~seen:(fun _ -> []) () in
  assert_that
    (Result.is_ok (Dodge_sticks.play steps_f [ forward 4000 ]))
    (equal_to ~printer:string_of_bool true);
  assert_that (List.length (sent_f ())) (equal_to ~printer:string_of_int 1)

(* A Pokémon whose feet show at this pixel: beside the player, a little ahead
   and to the left, about 1 s of running off. *)
let beside_left : Sv_readers.Overworld_pokemon.sighting =
  { x = 600.; y = 640.; w = 60.; h = 80.; grass = 0.8 }

(* The Pokémon fled from still stands ahead-left when the battle is over: the
   walk goes on to the right of it, with no standing step. *)
let runs_from_the_pokemon_fled_from _ =
  let seen t = if t > 1000. && t <= 1400. then [ beside_left ] else [] in
  let steps, sent, _ = fake ~battle_at:1000. ~seen () in
  assert_bool "played" (Result.is_ok (Dodge_sticks.play steps [ forward 5000 ]));
  match sent () with
  | _ :: after :: fled :: _ ->
      assert_bool "moving at once" (after.stick_y > 0.5);
      assert_bool "then right, away from it" (fled.stick_x > 0.3);
      assert_bool "on the next frame" (fled.at -. after.at <= 2. *. frame_ms)
  | _ -> assert_failure "no turn after the battle"

(* Unheld dialog stops (Continue) resume without counting toward the wild-battle
   limit. *)
let unheld_dialog_does_not_count_as_battle _ =
  let interrupts =
    Sv_actions.Walk_interrupt.
      [
        (1000., Battle_over);
        (2000., Continue);
        (3000., Battle_over);
        (4000., Continue);
      ]
  in
  let steps, sent, lines = fake ~interrupts ~seen:(fun _ -> []) () in
  assert_that (Dodge_sticks.play steps [ forward 6000 ]) is_ok;
  assert_that
    (List.map (fun s -> s.ms) (sent ()) |> List.filter (fun ms -> ms >= 500))
    (equal_to
       ~printer:(fun l -> String.concat "," (List.map string_of_int l))
       [ 6000; 5000; 4000; 3000; 2000 ]);
  assert_that (lines ())
    (equal_to ~printer:(String.concat " | ")
       [
         "Pokémon dodging: going on after a wild battle, 5000 ms left.";
         "Pokémon dodging: resuming after unheld dialog, 4000 ms left.";
         "Pokémon dodging: going on after a wild battle, 3000 ms left.";
         "Pokémon dodging: resuming after unheld dialog, 2000 ms left.";
       ])

(* Exceeding max_battles (3) with real wild battles still fails leg_interrupted. *)
let too_many_wild_battles_fail _ =
  let interrupts =
    Sv_actions.Walk_interrupt.
      [
        (1000., Battle_over);
        (2000., Battle_over);
        (3000., Battle_over);
        (4000., Battle_over);
      ]
  in
  let steps, sent, _ = fake ~interrupts ~seen:(fun _ -> []) () in
  let res =
    Dodge_sticks.play steps [ forward 6000 ]
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  assert_that res
    (is_error_and_holds (equal_to ~printer:Fun.id "leg_interrupted"));
  assert_that (List.length (sent ())) (equal_to ~printer:string_of_int 4)

(* A detour tail that completes without a frame callback must not re-schedule
   the same tail over and over. *)
let tail_without_frames_does_not_repeat _ =
  let empty_seen : Dodge_sticks.seen =
    {
      pokemon = [];
      marks = [];
      curious = [];
      rocks = [];
      walkable_ground = None;
    }
  in
  let clock = ref 0. in
  let lines = ref [] in
  let batch_n = ref 0 in
  let race cmds ~started ~turn =
    incr batch_n;
    let start = !clock in
    started start;
    let hold_ms = batch_ms cmds in
    if !batch_n = 1 then (
      let t = start +. 200. in
      clock := t;
      if turn ~t_ms:t { empty_seen with marks = [ mark_at 960. ] } then
        Some (Dodge_sticks.Turn t)
      else (
        clock := start +. float_of_int hold_ms;
        None))
    else if !batch_n = 2 then (
      (* Walk 800 ms off-line during the detour, then finish the main batch. *)
      let t = start +. 800. in
      clock := t;
      ignore (turn ~t_ms:t empty_seen);
      clock := start +. float_of_int hold_ms;
      None)
    else (
      (* Tail batch completes with no frame callbacks. *)
      clock := start +. float_of_int hold_ms;
      None)
  in
  let steps : Dodge_sticks.game_steps =
    {
      race;
      check_interrupt = (fun () -> Ok Sv_actions.Walk_interrupt.Continue);
      now = (fun () -> !clock);
      failed =
        (fun code detail ->
          { Engine_run.Failure.code; detail; repeats = false });
      log = (fun s -> lines := s :: !lines);
    }
  in
  assert_that (Dodge_sticks.play steps [ forward 1200 ]) is_ok;
  let tail_logs =
    List.filter (fun s -> String.ends_with ~suffix:"off the line)." s) !lines
  in
  assert_that (List.length tail_logs) (equal_to ~printer:string_of_int 1)

(* Walkable-ground centring steers gently right away from a left wall/cliff even
   with no wild Pokémon in view. *)
let ground_centering_steers_away_from_left_wall _ =
  let left_wall : Sv_readers.Walkable_ground.reading =
    {
      left = 0.15;
      centre = 0.35;
      right = 0.85;
      left_hazard = true;
      right_hazard = false;
      player_anchor = 0.01;
    }
  in
  let steps, sent, _ =
    fake ~walkable_ground:(fun _ -> Some left_wall) ~seen:(fun _ -> []) ()
  in
  assert_that (Dodge_sticks.play steps [ forward 2000 ]) is_ok;
  let steered_right = List.exists (fun s -> s.stick_x > 0.05) (sent ()) in
  assert_that steered_right (equal_to ~printer:string_of_bool true)

(* Walkable-ground hazard clamp blocks a wild-Pokémon dodge from turning left
   into a flagged left cliff/wall. *)
let ground_centering_clamps_dodge_away_from_cliff _ =
  let left_cliff : Sv_readers.Walkable_ground.reading =
    {
      left = 0.1;
      centre = 0.6;
      right = 0.85;
      left_hazard = true;
      right_hazard = false;
      player_anchor = 0.01;
    }
  in
  (* A "!" on the right normally asks to run left (stick_x < 0). *)
  let steps, sent, _ =
    fake
      ~marks:(fun t -> if t >= 200. && t <= 600. then [ mark_at 1250. ] else [])
      ~walkable_ground:(fun _ -> Some left_cliff)
      ~seen:(fun _ -> [])
      ()
  in
  assert_that (Dodge_sticks.play steps [ forward 2000 ]) is_ok;
  let turned_into_cliff = List.exists (fun s -> s.stick_x < -0.05) (sent ()) in
  assert_that turned_into_cliff (equal_to ~printer:string_of_bool false)

(* Walkable-ground centring away from a left wall must not ping-pong
   (+20 deg -> -5 deg -> +20 deg) with Line_place's pull back to the line when
   no Pokémon is in view. *)
let ground_centering_does_not_oscillate_with_back_to_line _ =
  let left_wall : Sv_readers.Walkable_ground.reading =
    {
      left = 0.15;
      centre = 0.35;
      right = 0.85;
      left_hazard = false;
      right_hazard = false;
      player_anchor = 0.01;
    }
  in
  let steps, sent, _ =
    fake ~walkable_ground:(fun _ -> Some left_wall) ~seen:(fun _ -> []) ()
  in
  assert_that (Dodge_sticks.play steps [ forward 2500 ]) is_ok;
  let steered_right = List.exists (fun s -> s.stick_x > 0.05) (sent ()) in
  let reversed_left = List.exists (fun s -> s.stick_x < -0.02) (sent ()) in
  assert_that steered_right (equal_to ~printer:string_of_bool true);
  assert_that reversed_left (equal_to ~printer:string_of_bool false)

(* Open hillside asymmetry (tree/shadow on left, wide grass on right, but
   centre >= 0.45 is wide open ahead) must not pull the walk off its planned
   route. *)
let ground_centering_stays_quiet_when_center_open _ =
  let hillside : Sv_readers.Walkable_ground.reading =
    {
      left = 0.35;
      centre = 0.75;
      right = 0.95;
      left_hazard = false;
      right_hazard = false;
      player_anchor = 0.01;
    }
  in
  let steps, sent, _ =
    fake ~walkable_ground:(fun _ -> Some hillside) ~seen:(fun _ -> []) ()
  in
  assert_that (Dodge_sticks.play steps [ forward 2000 ]) is_ok;
  let drifted = List.exists (fun s -> Float.abs s.stick_x > 0.05) (sent ()) in
  assert_that drifted (equal_to ~printer:string_of_bool false)

(* When all three lookahead sectors read low (e.g. level camera looking over a
   steep downhill horizon into distant scenery), centring must not drift toward
   whichever side happens to have slightly more pixels. *)
let ground_centering_stays_quiet_when_all_sectors_low _ =
  let downhill_horizon : Sv_readers.Walkable_ground.reading =
    {
      left = 0.12;
      centre = 0.14;
      right = 0.38;
      left_hazard = false;
      right_hazard = false;
      player_anchor = 0.01;
    }
  in
  let steps, sent, _ =
    fake
      ~walkable_ground:(fun _ -> Some downhill_horizon)
      ~seen:(fun _ -> [])
      ()
  in
  assert_that (Dodge_sticks.play steps [ forward 2000 ]) is_ok;
  let drifted = List.exists (fun s -> Float.abs s.stick_x > 0.05) (sent ()) in
  assert_that drifted (equal_to ~printer:string_of_bool false)

let cliff_fall_aborts_walk_immediately _ =
  let falling : Sv_readers.Walkable_ground.reading =
    {
      left = 0.5;
      centre = 0.5;
      right = 0.5;
      left_hazard = false;
      right_hazard = false;
      player_anchor = 0.;
    }
  in
  let steps, _, _ =
    fake ~walkable_ground:(fun _ -> Some falling) ~seen:(fun _ -> []) ()
  in
  let res =
    Dodge_sticks.play steps [ forward 10000 ]
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  assert_that res (is_error_and_holds (equal_to ~printer:Fun.id "leg_fell"))

let a_refused_stick_fails _ =
  let steps, sent, _ = fake ~seen:(fun _ -> []) () in
  let played = Dodge_sticks.play steps [ { (forward 3000) with x = 1.2 } ] in
  assert_that
    (Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code) played)
    (is_error_and_holds (equal_to ~printer:Fun.id "stick_refused"));
  assert_that (sent ()) is_empty

let () =
  run_test_tt_main
    ("dodge_sticks"
    >::: [
           "nothing in view: one batch, straight" >:: nothing_in_view;
           "a Pokémon ahead: away, then back" >:: turns_away_and_back;
           "a flickering sighting does not flutter the stick" >:: no_flutter;
           "a battle: the time left goes on" >:: goes_on_after_a_battle;
           "the rest is replayed after each turn" >:: time_is_kept;
           "a slow probe setup uses up no sticks"
           >:: slow_probe_setup_keeps_the_sticks;
           "a mark near the way ahead is run from" >:: runs_from_a_mark;
           "one frame of a mark is run through"
           >:: one_frame_of_a_mark_is_run_through;
           "a \"?\" near the way ahead is kept away from"
           >:: keeps_away_from_a_question_mark;
           "side and airborne \"?\" marks are ignored"
           >:: ignores_side_and_airborne_question_marks;
           "after a flee: away from the Pokémon fled from"
           >:: runs_from_the_pokemon_fled_from;
           "unheld dialog Continue does not count as a battle"
           >:: unheld_dialog_does_not_count_as_battle;
           "more than 3 real wild battles fail leg_interrupted"
           >:: too_many_wild_battles_fail;
           "detour tail without frames does not repeat"
           >:: tail_without_frames_does_not_repeat;
           "walkable-ground centring steers away from left wall"
           >:: ground_centering_steers_away_from_left_wall;
           "walkable-ground hazard clamp blocks dodge into cliff"
           >:: ground_centering_clamps_dodge_away_from_cliff;
           "walkable-ground centring does not oscillate with back_to_line"
           >:: ground_centering_does_not_oscillate_with_back_to_line;
           "walkable-ground centring stays quiet when center ahead is open"
           >:: ground_centering_stays_quiet_when_center_open;
           "walkable-ground centring stays quiet when all sectors read low"
           >:: ground_centering_stays_quiet_when_all_sectors_low;
           "a stick the daemon refuses fails the walk" >:: a_refused_stick_fails;
           "cliff fall aborts walk immediately with leg_fell"
           >:: cliff_fall_aborts_walk_immediately;
         ])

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

(* A batch: its first press's sticks, how long it would run, and when it was
   sent. *)
type sent = {
  stick_x : float;
  stick_y : float;
  camera_x : float;
  camera_y : float;
  ms : int;
  at : float;
}

let batch_ms cs =
  List.fold_left
    (fun a (c : Wire.command) ->
      match c with Press { hold_ms; _ } -> a + hold_ms | _ -> a)
    0 cs

let pair = function
  | Some s -> (s : Wire.stick :> float * float)
  | None -> (0., 0.)

let first_sticks cs =
  match (cs : Wire.command list) with
  | Press { left_stick; right_stick; _ } :: _ ->
      (pair left_stick, pair right_stick)
  | _ -> ((0., 0.), (0., 0.))

(* A "!" whose bar's centre is [x] pixels across the frame. *)
let mark_at x : Sv_readers.Alert_mark.mark =
  { x = x -. 8.; y = 300.; w = 16.; h = 60.; solid = 0.8; ring = 0.8 }

(* [seen t], [marks t] and [curious t] are the Pokémon, the "!" and the "?"
   that show at daemon time [t]; [battle_at] the time the battle menu comes up,
   once; [interrupts] a scripted sequence of (time, interrupt) stops. *)
let fake ?battle_at ?(interrupts = []) ?(marks = fun _ -> [])
    ?(curious = fun _ -> []) ?(corridor = fun _ -> None)
    ?(walkable_ground = fun _ -> None) ?(reaim = fun _ -> Ok ())
    ?(reaim_keyframe = fun _ ~turned:_ ~at_ms:_ -> Ok ()) ?(setup_ms = 0.)
    ?(looked = fun _ -> true) ~seen () =
  let clock = ref 0. in
  let sent = ref [] in
  let pending =
    ref
      (match battle_at with
      | Some at -> (at, Sv_walk.Map_walk.Battle_over) :: interrupts
      | None -> interrupts)
  in
  let next_intr = ref Sv_walk.Map_walk.Battle_over in
  let lines = ref [] in
  let race cs ~started ~turn ~keep:_ =
    let total = float_of_int (batch_ms cs) in
    (* [setup_ms]: the race's probes take that long to set up before the
       batch goes out (99.55: a key frame's uploads). *)
    clock := !clock +. setup_ms;
    let start = !clock in
    started start;
    let (stick_x, stick_y), (camera_x, camera_y) = first_sticks cs in
    sent :=
      { stick_x; stick_y; camera_x; camera_y; ms = batch_ms cs; at = start }
      :: !sent;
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
            let look = looked !clock in
            let seen : Dodge_sticks.seen =
              {
                looked = look;
                pokemon = (if look then seen !clock else []);
                doubtful = [];
                landmark = [];
                ground = None;
                marks = marks !clock;
                curious = curious !clock;
                rocks = [];
                keyframe = None;
                corridor = corridor !clock;
                walkable_ground =
                  (if look then walkable_ground !clock else None);
                ground_motion = Sv_walk.Visual_stall.unread;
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
      reaim_after_flee = reaim;
      reaim_keyframe;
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

(* In lanes mode the camera goes back to the top pitch while the walk runs. *)
let no_standing_after_a_battle_in_lanes _ =
  let steps, sent, _ = fake ~battle_at:1000. ~seen:(fun _ -> []) () in
  assert_bool "played"
    (Result.is_ok (Dodge_sticks.play steps ~lanes:true [ forward 3000 ]));
  match sent () with
  | [ _; after ] ->
      assert_bool "running" (after.stick_y > 0.9);
      assert_bool "camera going up" (after.camera_y < -0.9);
      assert_that after.ms (equal_to ~printer:string_of_int 2000)
  | l -> assert_failure (Printf.sprintf "%d batches" (List.length l))

let followed : Camera_aim.landmark =
  {
    template = "area-zero-station-2-second-tree.png";
    area = { x = 0; y = 0; w = 1920; h = 600 };
    target_x = 900;
    tolerance_px = 40;
    matcher = Grey_ncc { min_score = 0.6; scales = [ 1.0 ] };
  }

(* The re-aims a walk asks for, each with the batches sent before it. *)
let counting_reaim ?(result = Ok ()) () =
  let asked = ref [] in
  ( (fun (l : Camera_aim.landmark) ->
      asked := l.template :: !asked;
      result),
    fun () -> List.rev !asked )

(* No followed landmark: a fled battle goes on as before, no re-aim. *)
let no_follow_no_reaim _ =
  let reaim, asked = counting_reaim () in
  let steps, sent, _ = fake ~reaim ~battle_at:1000. ~seen:(fun _ -> []) () in
  assert_bool "played" (Result.is_ok (Dodge_sticks.play steps [ forward 3000 ]));
  assert_that (List.length (asked ())) (equal_to ~printer:string_of_int 0);
  assert_that (List.length (sent ())) (equal_to ~printer:string_of_int 2)

(* A followed landmark: the camera is re-aimed once after the flee, then the
   time left goes on. *)
let follow_reaims_after_a_flee _ =
  let reaim, asked = counting_reaim () in
  let steps, sent, _ = fake ~reaim ~battle_at:1000. ~seen:(fun _ -> []) () in
  assert_bool "played"
    (Result.is_ok (Dodge_sticks.play steps ~follow:followed [ forward 3000 ]));
  assert_that (asked ())
    (equal_to ~printer:(String.concat ",") [ followed.template ]);
  assert_that
    (List.map (fun s -> s.ms) (sent ()))
    (equal_to
       ~printer:(fun l -> String.concat "," (List.map string_of_int l))
       [ 3000; 2000 ])

(* No battle, no re-aim, even with a followed landmark. *)
let follow_no_battle_no_reaim _ =
  let reaim, asked = counting_reaim () in
  let steps, _, _ = fake ~reaim ~seen:(fun _ -> []) () in
  assert_bool "played"
    (Result.is_ok (Dodge_sticks.play steps ~follow:followed [ forward 3000 ]));
  assert_that (List.length (asked ())) (equal_to ~printer:string_of_int 0)

(* A landmark lost after the flee fails the walk before any blind stick. *)
let lost_landmark_fails_the_walk _ =
  let lost =
    {
      Engine_run.Failure.code = "landmark_lost_after_flee";
      detail = "not seen";
      repeats = false;
    }
  in
  let reaim, _ = counting_reaim ~result:(Error lost) () in
  let steps, sent, _ = fake ~reaim ~battle_at:1000. ~seen:(fun _ -> []) () in
  (match Dodge_sticks.play steps ~follow:followed [ forward 3000 ] with
  | Ok () -> assert_failure "walked on blind"
  | Error c ->
      assert_that c.code (equal_to ~printer:Fun.id "landmark_lost_after_flee"));
  assert_that (List.length (sent ())) (equal_to ~printer:string_of_int 1)

(* Unheld dialog stops (Continue) resume without counting toward the wild-battle
   limit or triggering a post-flee re-aim. *)
let unheld_dialog_does_not_count_as_battle _ =
  let reaim, asked = counting_reaim () in
  let interrupts =
    Sv_walk.Map_walk.
      [
        (1000., Battle_over);
        (2000., Continue);
        (3000., Battle_over);
        (4000., Continue);
      ]
  in
  let steps, sent, lines = fake ~reaim ~interrupts ~seen:(fun _ -> []) () in
  assert_that (Dodge_sticks.play steps ~follow:followed [ forward 6000 ]) is_ok;
  assert_that (asked ())
    (equal_to ~printer:(String.concat ",")
       [ followed.template; followed.template ]);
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

(* With keyframe steering, Continue does not call reaim_keyframe while
   Battle_over still does. *)
let unheld_dialog_skips_keyframe_reaim _ =
  let reaimed_at = ref [] in
  let reaim_keyframe _ ~turned:_ ~at_ms =
    reaimed_at := at_ms :: !reaimed_at;
    Ok ()
  in
  let steer : Sv_rules.Keyframe_steer.t = { waypoints = []; reaim = true } in
  let interrupts =
    Sv_walk.Map_walk.
      [
        (1000., Battle_over);
        (2000., Continue);
        (3000., Battle_over);
        (4000., Continue);
      ]
  in
  let steps, _, _ = fake ~reaim_keyframe ~interrupts ~seen:(fun _ -> []) () in
  assert_that (Dodge_sticks.play steps ~steer [ forward 6000 ]) is_ok;
  assert_that (List.rev !reaimed_at)
    (equal_to
       ~printer:(fun l -> String.concat "," (List.map string_of_float l))
       [ 1000.; 3000. ])

(* Exceeding max_battles (3) with real wild battles still fails leg_interrupted. *)
let too_many_wild_battles_fail _ =
  let interrupts =
    Sv_walk.Map_walk.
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

let corridor_centres_and_taps_within_budget _ =
  let left_wall =
    Some
      { Sv_readers.Corridor_surface.left = 0.05; centre = 0.50; right = 0.55 }
  in
  let steps, sent, _ =
    fake ~corridor:(fun _ -> left_wall) ~seen:(fun _ -> []) ()
  in
  assert_that (Dodge_sticks.play steps [ forward 4000 ]) is_ok;
  let batches = List.filter (fun s -> s.at < 4000.) (sent ()) in
  let xs = List.map (fun s -> s.stick_x) batches in
  assert_that (List.fold_left Float.max 0. xs) (gt (module Float_ord) 0.1);
  assert_that xs (each (ge (module Float_ord) 0.));
  let right_taps = List.filter (fun s -> s.camera_x > 0.5) batches in
  assert_that (List.length right_taps) (ge (module Int_ord) 1);
  assert_that (List.length right_taps) (le (module Int_ord) 4)

let corridor_clamp_blocks_dodge_into_wall _ =
  let left_wall =
    Some
      { Sv_readers.Corridor_surface.left = 0.20; centre = 0.40; right = 0.55 }
  in
  let seen t = if t <= 1000. then [ ahead ] else [] in
  let steps, sent, _ = fake ~corridor:(fun _ -> left_wall) ~seen () in
  assert_that (Dodge_sticks.play steps [ forward 3000 ]) is_ok;
  let during_leg = List.filter (fun s -> s.at < 3000.) (sent ()) in
  let xs = List.map (fun s -> s.stick_x) during_leg in
  assert_that xs (each (ge (module Float_ord) 0.))

let stalled_fails_leg_stalled _ =
  let steps, _, _ = fake ~seen:(fun _ -> []) () in
  let stalled_steps =
    {
      steps with
      race =
        (fun _ ~started ~turn:_ ~keep:_ ->
          started 0.;
          Some (Dodge_sticks.Stalled 1900));
    }
  in
  let res =
    Dodge_sticks.play stalled_steps [ forward 3000 ]
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  assert_that res (is_error_and_holds (equal_to ~printer:Fun.id "leg_stalled"))

(* A detour tail that completes without a frame callback must not re-schedule
   the same tail over and over. *)
let tail_without_frames_does_not_repeat _ =
  let empty_seen : Dodge_sticks.seen =
    {
      looked = true;
      pokemon = [];
      doubtful = [];
      ground_motion = Sv_walk.Visual_stall.unread;
      landmark = [];
      ground = None;
      marks = [];
      curious = [];
      rocks = [];
      keyframe = None;
      corridor = None;
      walkable_ground = None;
    }
  in
  let clock = ref 0. in
  let lines = ref [] in
  let batch_n = ref 0 in
  let race cmds ~started ~turn ~keep:_ =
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
      check_interrupt = (fun () -> Ok Sv_walk.Map_walk.Continue);
      reaim_after_flee = (fun _ -> Ok ());
      reaim_keyframe = (fun _ ~turned:_ ~at_ms:_ -> Ok ());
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
   (+20 deg -> -5 deg -> +20 deg) with Pokemon_dodge's back_to_line pull when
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

(* The player's pack is not red, or a companion hides it: a planned walk still
   runs its batch to the end. *)
let a_planned_walk_runs_on_with_no_player_seen _ =
  let unseen : Sv_readers.Walkable_ground.reading =
    {
      left = 0.5;
      centre = 0.5;
      right = 0.5;
      left_hazard = false;
      right_hazard = false;
      player_anchor = 0.;
    }
  in
  let steps, sent, _ =
    fake ~walkable_ground:(fun _ -> Some unseen) ~seen:(fun _ -> []) ()
  in
  let planned : Sv_walk.Planned_dodge.leg =
    { tilt = 14.; room = Sv_walk.Free_way.not_measured }
  in
  assert_that (Dodge_sticks.play steps ~planned [ forward 12000 ]) is_ok;
  assert_that (sent ()) (size_is 1)

(* One side blocked, the other open. *)
let open_on ~left ~right : Sv_readers.Walkable_ground.reading =
  {
    left;
    centre = 0.7;
    right;
    left_hazard = left < right;
    right_hazard = right < left;
    player_anchor = 0.01;
  }

let planned : Sv_walk.Planned_dodge.leg =
  { tilt = 14.; room = Sv_walk.Free_way.not_measured }

(* A planned walk runs ground its recording proved while on its line, a wall
   beside it or not: the ground's look alone turns nothing. *)
let a_planned_walk_keeps_its_line_beside_a_wall _ =
  let wall = { (open_on ~left:0.15 ~right:0.85) with centre = 0.35 } in
  let steps, sent, _ =
    fake ~walkable_ground:(fun _ -> Some wall) ~seen:(fun _ -> []) ()
  in
  assert_that (Dodge_sticks.play steps ~planned [ forward 2000 ]) is_ok;
  assert_that (sent ()) (size_is 1)

(* The sticks' sideways parts while a Pokémon shows ahead at [x]. *)
let sideways_past ?looked ~x ground =
  let steps, sent, _ =
    fake ?looked
      ~walkable_ground:(fun _ -> Some ground)
      ~seen:(fun t -> if t <= 1500. then [ { ahead with x } ] else [])
      ()
  in
  assert_that (Dodge_sticks.play steps ~planned [ forward 2000 ]) is_ok;
  sent ()
  |> List.filter (fun s -> s.at <= 1500.)
  |> List.map (fun s -> s.stick_x)

let furthest side xs = List.fold_left (fun a x -> Float.max a (side *. x)) 0. xs

(* The Pokémon stands a little right of the way: the shorter way round it, on
   the left, is blocked. *)
let takes_the_open_side ?looked _ =
  let xs = sideways_past ?looked ~x:960. (open_on ~left:0.1 ~right:0.9) in
  assert_that (furthest 1. xs) (gt (module Float_ord) 0.2);
  assert_that (furthest (-1.) xs) (le (module Float_ord) 0.2)

(* A frame between two looks says nothing of the ground: the cliff of the last
   look still stands. *)
let the_open_side_holds_between_looks =
  takes_the_open_side ~looked:(fun t -> Float.rem t 300. < 2. *. frame_ms)

(* Whether each race that ended early left its sticks running. *)
let kept_running ?planned () =
  let steps, _, _ =
    fake ~seen:(fun t -> if t <= 1500. then [ ahead ] else []) ()
  in
  let kept = ref [] in
  let race cs ~started ~turn ~keep =
    let stop = steps.race cs ~started ~turn ~keep in
    let runs_on = Option.fold ~none:false ~some:(fun keep -> keep ()) keep in
    if Option.is_some stop then kept := runs_on :: !kept;
    stop
  in
  assert_that
    (Dodge_sticks.play { steps with race } ?planned [ forward 2000 ])
    is_ok;
  !kept

(* Whether the walk turns from a Pokémon that shows in the same pixels, once its
   camera has been pushed so for a second. *)
let turns_after_a_push up =
  let push = { (forward 1000) with right_stick = (0., up) } in
  let far = { ahead with y = 500.; w = 30.; h = 40. } in
  let seen t = if t > 1500. && t <= 2500. then [ far ] else [] in
  let steps, sent, _ = fake ~seen () in
  assert_that
    (Dodge_sticks.play steps
       ~planned:{ planned with tilt = Sv_walk.Counted_tilt.usual }
       [ push; forward 3000 ])
    is_ok;
  List.exists (fun s -> Float.abs s.stick_x > 0.2) (sent ())

(* Low in a picture taken from high up is near; in one taken level it is not. *)
let places_by_the_tilt_the_sticks_made _ =
  let turns = equal_to ~printer:string_of_bool in
  assert_that (turns_after_a_push (-1.)) (turns true);
  assert_that (turns_after_a_push 1.) (turns false)

let every_turn kept =
  all_of [ not_ is_empty; each (equal_to ~printer:string_of_bool kept) ]

let only_a_planned_turn_keeps_the_stick _ =
  assert_that (kept_running ~planned ()) (every_turn true);
  assert_that (kept_running ()) (every_turn false)

(* Moves with nothing left to run are no finished walk: it stands where they
   have it stand. *)
let nothing_left_to_run_still_stands _ =
  let steps, sent, _ = fake ~seen:(fun _ -> []) () in
  let stand = { (forward 5000) with y = 0. } in
  assert_that (Dodge_sticks.play steps ~planned [ forward 0; stand ]) is_ok;
  assert_that (total (sent ())) (equal_to ~printer:string_of_int 5000)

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
           "after a battle in lanes: no standing step"
           >:: no_standing_after_a_battle_in_lanes;
           "no follow: no re-aim after a flee" >:: no_follow_no_reaim;
           "follow: re-aimed after a flee" >:: follow_reaims_after_a_flee;
           "follow, no battle: no re-aim" >:: follow_no_battle_no_reaim;
           "follow: a lost landmark fails the walk"
           >:: lost_landmark_fails_the_walk;
           "unheld dialog Continue does not count as a battle or re-aim"
           >:: unheld_dialog_does_not_count_as_battle;
           "unheld dialog Continue skips keyframe re-aim"
           >:: unheld_dialog_skips_keyframe_reaim;
           "more than 3 real wild battles fail leg_interrupted"
           >:: too_many_wild_battles_fail;
           "corridor centring steers toward open floor and taps within budget"
           >:: corridor_centres_and_taps_within_budget;
           "corridor wall clamp blocks wild-Pokémon dodge into narrow wall"
           >:: corridor_clamp_blocks_dodge_into_wall;
           "confirmed visual stall fails leg_stalled"
           >:: stalled_fails_leg_stalled;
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
           "a planned walk keeps its line beside a wall"
           >:: a_planned_walk_keeps_its_line_beside_a_wall;
           "a planned dodge takes the open side" >:: takes_the_open_side;
           "the open side holds between two looks"
           >:: the_open_side_holds_between_looks;
           "a planned walk places by the tilt its sticks made"
           >:: places_by_the_tilt_the_sticks_made;
           "only a planned walk's turn keeps the stick held"
           >:: only_a_planned_turn_keeps_the_stick;
           "nothing left to run: the walk still stands"
           >:: nothing_left_to_run_still_stands;
           "a stick the daemon refuses fails the walk" >:: a_refused_stick_fails;
           "a planned walk runs on with no player seen"
           >:: a_planned_walk_runs_on_with_no_player_seen;
           "cliff fall aborts walk immediately with leg_fell"
           >:: cliff_fall_aborts_walk_immediately;
         ])

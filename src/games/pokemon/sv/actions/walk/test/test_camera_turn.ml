(* Sv_walk.Camera_turn: closed-loop camera turns toward a compass heading
   via minimap N readings, including retry on transient single-frame unread
   flickers and failing with [direction_unread] when N stays unreadable.

   Fakes: [fake_game_steps] feeds a scripted queue of north-angle readings and
   records right-stick pushes without a live console; [fake_camera] turns at a
   set rate per ms of push. *)

open OUnit2
open Matchers
module CT = Sv_walk.Camera_turn

let north_angle_of_deg heading_deg =
  let d = Float.rem (360. -. heading_deg) 360. in
  let d = if d < 0. then d +. 360. else d in
  d /. 360. *. 2. *. Float.pi

let fake_game_steps ?(by_map = []) readings =
  let queue = ref readings in
  let map_queue = ref by_map in
  let pushes = ref 0 in
  let steps : CT.game_steps =
    {
      read_north =
        (fun () ->
          match !queue with
          | [] -> None
          | r :: rest ->
              queue := rest;
              r);
      submit =
        (fun cs ->
          (* A wait alone pushes nothing. *)
          if List.exists (function Wire.Wait _ -> false | _ -> true) cs then
            incr pushes);
      read_north_by_map =
        (fun () ->
          match !map_queue with
          | [] -> None
          | r :: rest ->
              map_queue := rest;
              r);
      unlock_minimap = (fun () -> Ok ());
      minimap_unlocked = (fun () -> false);
      record_minimap_unlocked = ignore;
      log = (fun _ -> ());
    }
  in
  (steps, pushes)

let test_retries_transient_unread _ =
  let steps, pushes =
    fake_game_steps
      [
        Some (north_angle_of_deg 260.);
        None;
        None;
        Some (north_angle_of_deg 270.);
      ]
  in
  let res = CT.face steps ~heading_deg:270. in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that !pushes (equal_to 1)

(* A wild Pokémon's icon on the N: the nudge does not uncover it, a wait
   does. Each unread attempt reads 5 times. *)
let test_hidden_north_waits_for_an_icon_to_move _ =
  let unread n = List.init n (fun _ -> None) in
  let steps, pushes =
    fake_game_steps (unread 10 @ unread 5 @ [ Some (north_angle_of_deg 270.) ])
  in
  let res = CT.face steps ~heading_deg:270. in
  assert_that res (is_ok_and_holds (equal_to ()));
  (* One nudge (a push), then waits, which push nothing. *)
  assert_that !pushes (equal_to 1)

(* The N stays hidden: the nudge and the waits fail, the map gives 260 deg,
   one push, then 270 deg from the map again. *)
let test_hidden_north_read_from_the_map _ =
  let steps, pushes =
    fake_game_steps
      ~by_map:[ Some (north_angle_of_deg 260.); Some (north_angle_of_deg 270.) ]
      []
  in
  let res = CT.face steps ~heading_deg:270. in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_bool "expected pushes" (!pushes > 1)

let test_fails_when_persistently_unread _ =
  let steps, _ = fake_game_steps [ None; None; None; None; None ] in
  let res = CT.face steps ~heading_deg:270. in
  assert_that res
    (is_error_and_holds
       (matching
          (fun (c : Engine_run.Failure.cause) -> Some c.code)
          (equal_to "direction_unread")))

(* The Academy's objective marker covers the N once the camera faces north:
   after one push from 90 deg the N reads no more. *)
let test_hidden_north_after_push_arrives _ =
  let steps, pushes =
    fake_game_steps [ Some (north_angle_of_deg 90.); None; None; None; None ]
  in
  let res = CT.face steps ~heading_deg:0. in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that !pushes (equal_to 1)

(* The camera starts facing the marker: one nudge, then the N reads at 10 deg
   and the turn goes on to 270 deg. *)
let test_hidden_north_at_start_nudges _ =
  let steps, pushes =
    fake_game_steps
      ([ None; None; None; None; None ]
      @ [ Some (north_angle_of_deg 10.); Some (north_angle_of_deg 270.) ])
  in
  let res = CT.face steps ~heading_deg:270. in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that !pushes (equal_to 2)

(* A camera that turns at [deg_per_ms_at magnitude] for each ms the right
   stick is held, x < 0 turning the N anticlockwise (its angle up); [rates]
   scales the turn of push k by its k-th entry (then 1). The N reads
   exactly. *)
type camera = {
  angles : float list ref;
  pushes : int ref;
  sticks : (float * int) list ref;  (** each push's tilt and hold, last first *)
}

let deg_to_rad deg = deg /. 360. *. 2. *. Float.pi

(* What one checkpoint run's turns share: whether one proved the minimap
   unlocked. *)
let run_memory () = ref false

let fake_camera ?(rates = []) ?(memory = run_memory ()) ~deg_per_ms_at
    heading_deg =
  let angle = ref (north_angle_of_deg heading_deg) in
  let rates = ref rates in
  let cam = { angles = ref [ !angle ]; pushes = ref 0; sticks = ref [] } in
  let turn hold_ms (x, _) =
    let rate =
      match !rates with
      | [] -> 1.
      | r :: rest ->
          rates := rest;
          r
    in
    let deg = rate *. deg_per_ms_at (Float.abs x) *. float_of_int hold_ms in
    angle := !angle +. if x < 0. then deg_to_rad deg else -.deg_to_rad deg;
    incr cam.pushes;
    cam.sticks := (x, hold_ms) :: !(cam.sticks);
    cam.angles := !angle :: !(cam.angles)
  in
  let submit =
    List.iter (function
      | Wire.Press { right_stick = Some s; hold_ms; _ } ->
          turn hold_ms (s :> float * float)
      | _ -> ())
  in
  let steps : CT.game_steps =
    {
      read_north = (fun () -> Some !angle);
      read_north_by_map = (fun () -> None);
      submit;
      unlock_minimap = (fun () -> Ok ());
      minimap_unlocked = (fun () -> !memory);
      record_minimap_unlocked = (fun () -> memory := true);
      log = (fun _ -> ());
    }
  in
  (steps, cam)

(* The console's floor push, magnitude 0.117 for 64 ms, turned about 1 deg
   (2026-12-11 log); the camera here turns in proportion to the tilt. *)
let console_rate magnitude = magnitude /. 0.117 /. 64.

let gaps_deg cam ~target_deg =
  List.rev_map
    (fun a ->
      Float.abs (CT.gap ~current:a ~target:(north_angle_of_deg target_deg))
      *. 360. /. (2. *. Float.pi))
    !(cam.angles)

module Float_order = struct
  type t = float

  let compare = Float.compare
  let show = string_of_float
end

module Int_order = struct
  type t = int

  let compare = Int.compare
  let show = string_of_int
end

let within_close_enough = lt (module Float_order) 0.6

let test_small_gap_settles_in_two_pushes _ =
  let steps, cam = fake_camera ~deg_per_ms_at:console_rate 25. in
  let res = CT.face steps ~heading_deg:30. in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that !(cam.pushes) (le (module Int_order) 2);
  assert_that
    (List.nth (gaps_deg cam ~target_deg:30.) !(cam.pushes))
    within_close_enough

let test_large_gap_settles_in_few_pushes _ =
  let steps, cam = fake_camera ~deg_per_ms_at:console_rate 10. in
  let res = CT.face steps ~heading_deg:100. in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that !(cam.pushes) (le (module Int_order) 4)

(* Each push's change in the gap, in degrees. *)
let rec gap_changes = function
  | a :: (b :: _ as rest) -> (b -. a) :: gap_changes rest
  | _ -> []

(* The camera turns 30% faster or slower from push to push: the gap still
   shrinks every push and the turn stops within close_enough. *)
let test_changing_rate_converges_without_oscillating _ =
  let steps, cam =
    fake_camera
      ~rates:[ 1.; 1.3; 0.7; 1.3; 0.7; 1.3; 0.7; 1.3 ]
      ~deg_per_ms_at:console_rate 25.
  in
  let res = CT.face steps ~heading_deg:30. in
  assert_that res (is_ok_and_holds (equal_to ()));
  let gaps = gaps_deg cam ~target_deg:30. in
  assert_that (gap_changes gaps) (each (lt (module Float_order) 0.));
  assert_that (List.nth gaps !(cam.pushes)) within_close_enough;
  assert_that !(cam.pushes) (le (module Int_order) 5)

(* The lock probe: the right stick full left for 800 ms. *)
let lock_probe = (-1., 800)
let probes sticks = List.length (List.filter (( = ) lock_probe) sticks)

(* The run's first turn reads the N off north, which proves the minimap
   unlocked; its second starts pointing north and probes no lock. *)
let test_turn_after_off_north_read_does_not_probe _ =
  let steps, cam = fake_camera ~deg_per_ms_at:console_rate 90. in
  let first = CT.face steps ~heading_deg:0. in
  assert_that first (is_ok_and_holds (equal_to ()));
  let before = !(cam.sticks) in
  let second = CT.face steps ~heading_deg:90. in
  assert_that second (is_ok_and_holds (equal_to ()));
  let added = List.length !(cam.sticks) - List.length before in
  let second_sticks = List.filteri (fun i _ -> i < added) !(cam.sticks) in
  assert_bool "second turn pushed" (added > 0);
  assert_that (probes second_sticks) (equal_to 0)

(* The run's first turn starts pointing north: nothing proves the minimap
   unlocked yet, so it probes as the fork does. *)
let test_first_turn_pointing_north_probes _ =
  let steps, cam = fake_camera ~deg_per_ms_at:console_rate 0. in
  let res = CT.face steps ~heading_deg:90. in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that (List.hd (List.rev !(cam.sticks))) (equal_to lock_probe);
  assert_that (probes !(cam.sticks)) (equal_to 1)

(* A locked minimap whose N reads north throughout: the first turn probes and
   unlocks it; the second probes and unlocks no more. *)
let test_turn_after_unlock_does_not_probe _ =
  let memory = run_memory () in
  let sticks = ref [] and unlocks = ref 0 in
  let steps : CT.game_steps =
    {
      read_north = (fun () -> Some (north_angle_of_deg 0.));
      read_north_by_map = (fun () -> None);
      submit =
        List.iter (function
          | Wire.Press { right_stick = Some s; hold_ms; _ } ->
              let x, _ = (s :> float * float) in
              sticks := (x, hold_ms) :: !sticks
          | _ -> ());
      unlock_minimap =
        (fun () ->
          incr unlocks;
          Ok ());
      minimap_unlocked = (fun () -> !memory);
      record_minimap_unlocked = (fun () -> memory := true);
      log = (fun _ -> ());
    }
  in
  assert_that (CT.face steps ~heading_deg:0.) (is_ok_and_holds (equal_to ()));
  assert_that (!unlocks, probes !sticks) (equal_to (1, 1));
  assert_that (CT.face steps ~heading_deg:0.) (is_ok_and_holds (equal_to ()));
  assert_that (!unlocks, probes !sticks) (equal_to (1, 1))

let test_heading_gap_deg_wraps _ =
  assert_that (CT.heading_gap_deg 355. 5.) (equal_to 10.);
  assert_that (CT.heading_gap_deg 5. 355.) (equal_to 10.);
  assert_that (CT.heading_gap_deg 10. 25.) (equal_to 15.);
  assert_that (CT.heading_gap_deg 0. 180.) (equal_to 180.)

let test_persistently_unread_undoes_nudge _ =
  let sticks = ref [] in
  let steps : CT.game_steps =
    {
      read_north = (fun () -> None);
      read_north_by_map = (fun () -> None);
      submit =
        List.iter (function
          | Wire.Press { right_stick = Some s; hold_ms; _ } ->
              let x, _ = (s :> float * float) in
              sticks := (x, hold_ms) :: !sticks
          | _ -> ());
      unlock_minimap = (fun () -> Ok ());
      minimap_unlocked = (fun () -> false);
      record_minimap_unlocked = ignore;
      log = (fun _ -> ());
    }
  in
  let res = CT.face steps ~heading_deg:270. in
  assert_that res
    (is_error_and_holds
       (matching
          (fun (c : Engine_run.Failure.cause) -> Some c.code)
          (equal_to "direction_unread")));
  assert_that (List.rev !sticks) (equal_to [ (-1., 400); (1., 400) ])

let () =
  run_test_tt_main
    ("Sv_walk.Camera_turn"
    >::: [
           "retries transient unreadable frames"
           >:: test_retries_transient_unread;
           "fails with direction_unread after consecutive misses"
           >:: test_fails_when_persistently_unread;
           "persistently unread undoes its opening nudge"
           >:: test_persistently_unread_undoes_nudge;
           "heading_gap_deg wraps across north" >:: test_heading_gap_deg_wraps;
           "a north hidden right after a push has arrived"
           >:: test_hidden_north_after_push_arrives;
           "a north hidden from the start is nudged into view"
           >:: test_hidden_north_at_start_nudges;
           "a north still hidden after the nudge is waited for"
           >:: test_hidden_north_waits_for_an_icon_to_move;
           "a north the waits do not uncover is read from the map"
           >:: test_hidden_north_read_from_the_map;
           "a 5 deg gap settles in two pushes"
           >:: test_small_gap_settles_in_two_pushes;
           "a 90 deg gap settles in a few pushes"
           >:: test_large_gap_settles_in_few_pushes;
           "a changing turn rate still converges without oscillating"
           >:: test_changing_rate_converges_without_oscillating;
           "a turn after an N read off north probes no lock"
           >:: test_turn_after_off_north_read_does_not_probe;
           "a run's first turn pointing north probes the lock"
           >:: test_first_turn_pointing_north_probes;
           "a turn after an unlock probes no lock"
           >:: test_turn_after_unlock_does_not_probe;
         ])

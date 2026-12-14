(* Map_pan.run against a fake map: a made-up texture of grey discs, 2400x2400
   map px, its window (375x198, as Sv_readers.Map_shift.window_of cuts) read
   about the cursor's true spot, so the real Map_shift measures each move. The
   stick moves the cursor as measured on the console: 0.30 px per ms held, in
   10 px steps, give or take one step at random ([jitter]); [gain] and a random
   share of the pulse ([spread], each way) along it and across it model a
   cursor off that model. The cursor may start away from where the fly table
   says ([start], a wrong table entry). A window may go unread ([unread]). *)

open OUnit2
open Matchers
module Pan = Sv_walk.Map_pan
module Gray_pgm = Sv_readers.Gray_pgm

let map_w = 2400
let map_h = 2400
let window_w = 375
let window_h = 198

(* The cursor's spot in the window, as Map_shift's box puts it. *)
let cursor_x = 140
let cursor_y = 88

let texture =
  lazy
    (let rng = Random.State.make [| 7 |] in
     let px = Bytes.make (map_w * map_h) (Char.chr 128) in
     let disc () =
       let cx = Random.State.int rng map_w
       and cy = Random.State.int rng map_h in
       let r = 3 + Random.State.int rng 14 and v = Random.State.int rng 256 in
       for y = max 0 (cy - r) to min (map_h - 1) (cy + r) do
         for x = max 0 (cx - r) to min (map_w - 1) (cx + r) do
           if ((x - cx) * (x - cx)) + ((y - cy) * (y - cy)) <= r * r then
             Bytes.set px ((y * map_w) + x) (Char.chr v)
         done
       done
     in
     for _ = 1 to 23_000 do
       disc ()
     done;
     Bytes.to_string px)

(* The window with the cursor at (east, north) from the map's middle. *)
let window_at (east, north) : Gray_pgm.t =
  let tex = Lazy.force texture in
  let left = (map_w / 2) + int_of_float (Float.round east) - cursor_x
  and top = (map_h / 2) - int_of_float (Float.round north) - cursor_y in
  let pixels =
    String.init (window_w * window_h) (fun i ->
        let x = left + (i mod window_w) and y = top + (i / window_w) in
        if x >= 0 && x < map_w && y >= 0 && y < map_h then tex.[(y * map_w) + x]
        else Char.chr 0)
  in
  { width = window_w; height = window_h; pixels }

type fake = {
  steps : Pan.game_steps;
  start_window : Gray_pgm.t;  (** The window at the cursor's true start. *)
  moved : unit -> float * float;  (** The cursor's true move so far. *)
  logs : string list ref;
}

let fake ?(gain = 1.) ?(spread = 0.) ?(jitter = true) ?(start = (0., 0.))
    ?(unread = fun _ -> false) ~seed () =
  let rng = Random.State.make [| seed |] in
  let spot = ref start and reads = ref 0 and logs = ref [] in
  let step_jitter () = if jitter then Random.State.int rng 3 - 1 else 0 in
  let noise () = spread *. ((2. *. Random.State.float rng 1.) -. 1.) in
  let press ({ stick = sx, sy; hold_ms } : Sv_rules.Fly_route.pulse)
      ~release_ms:_ =
    let steps = Float.round (0.30 *. float_of_int hold_ms /. 10.) in
    let steps = Float.max 0. (steps +. float_of_int (step_jitter ())) in
    let px = gain *. 10. *. steps in
    let along = px *. (1. +. noise ()) and across = px *. noise () in
    let e, n = !spot in
    spot :=
      ( e +. (sx *. along) +. (sy *. across),
        n +. (sy *. along) +. (sx *. across) )
  in
  let read_window () =
    incr reads;
    if unread !reads then None else Some (window_at !spot)
  in
  let log line = logs := line :: !logs in
  {
    steps = { read_window; press; log };
    start_window = window_at start;
    moved =
      (fun () ->
        let e, n = !spot and e0, n0 = start in
        (e -. e0, n -. n0));
    logs;
  }

let ends_near ~east ~north f =
  let left =
    Pan.run f.steps ~start:f.start_window ~east_px:east ~north_px:north
  in
  let e, n = f.moved () in
  let off = Float.hypot (east -. e) (north -. n) in
  Printf.printf
    "map pan to (%.0f, %.0f): at (%.0f, %.0f), %.1f px off, %d pulses\n" east
    north e n off
    (List.length !(f.logs) - 1);
  (* The windows sit on whole px, so the truth may be half a px past the
     move's own count on each axis. *)
  assert_that off (le (module Float_ord) (Pan.limits.arrive_px +. 1.));
  assert_that
    (Float.hypot left.east left.north)
    (le (module Float_ord) Pan.limits.arrive_px)

(* The console's pan from Glaseado's Center to the Academy, about 1000 px. *)
let far_east = -620.
let far_north = -790.

let test_exact_stick _ =
  ends_near ~east:far_east ~north:far_north (fake ~seed:1 ())

let test_overshoot_and_drift _ =
  List.iter
    (fun seed ->
      ends_near ~east:far_east ~north:far_north
        (fake ~gain:1.2 ~spread:0.15 ~seed ()))
    [ 1; 2; 3 ]

let test_undershoot_and_drift _ =
  ends_near ~east:700. ~north:450. (fake ~gain:0.8 ~spread:0.15 ~seed:4 ())

(* Every third read fails: the window is read again. *)
let test_unread_windows _ =
  ends_near ~east:far_east ~north:far_north
    (fake ~gain:1.2 ~spread:0.1 ~unread:(fun k -> k mod 3 = 0) ~seed:5 ())

(* No window reads at all: each pulse counts as pressed, one per step, and
   the move ends where the pulses say. *)
let test_no_window_reads _ =
  let f = fake ~unread:(fun _ -> true) ~seed:9 () in
  let left = Pan.run f.steps ~start:f.start_window ~east_px:300. ~north_px:0. in
  assert_that left.east (le (module Float_ord) Pan.limits.arrive_px);
  assert_that (List.length !(f.logs)) (equal_to 4)

let test_short_move _ =
  ends_near ~east:25. ~north:(-12.) (fake ~gain:1.2 ~spread:0.15 ~seed:6 ())

(* A wrong fly-table entry: the cursor starts 200 px from where the table
   says. The move itself still ends within 10 px of what was asked; the place
   stays 200 px away, for the snap onto its icon to find. *)
let test_wrong_table_entry _ =
  ends_near ~east:far_east ~north:far_north
    (fake ~start:(160., -120.) ~seed:11 ())

let test_already_there _ =
  let f = fake ~seed:7 () in
  ignore
    (Pan.run f.steps ~start:f.start_window ~east_px:4. ~north_px:(-6.)
      : Pan.offset);
  assert_that (f.moved ()) (equal_to (0., 0.))

let test_logs_each_pulse _ =
  let f = fake ~seed:8 () in
  ignore
    (Pan.run f.steps ~start:f.start_window ~east_px:100. ~north_px:0.
      : Pan.offset);
  assert_that (List.rev !(f.logs)) (each (contains_substring "SV fly: "))

(* With no window at the start (no probe), the route's own pulses, open loop. *)
let test_move_without_window_presses_the_route _ =
  let f = fake ~unread:(fun _ -> true) ~seed:10 () in
  let routed = ref [] in
  let press pulse ~release_ms = routed := (pulse, release_ms) :: !routed in
  let steps = { f.steps with press } in
  let route =
    Sv_rules.Fly_route.
      {
        switch_to = None;
        east_px = 100.;
        north_px = -200.;
        pulses = pulses ~east_px:100. ~north_px:(-200.);
        snap_to = Pokecenter;
      }
  in
  Pan.move steps route;
  assert_that (List.rev !routed)
    (equal_to
       (List.mapi (fun i p -> (p, if i = 1 then 800 else 250)) route.pulses));
  assert_that (f.moved ()) (equal_to (0., 0.))

let test_pulse_of_whole_steps _ =
  assert_that
    (Pan.pulse_of { east = -120.; north = 0. })
    (equal_to { Sv_rules.Fly_route.stick = (-1., 0.); hold_ms = 400 });
  assert_that
    (Pan.pulse_of { east = 0.; north = 4. })
    (equal_to { Sv_rules.Fly_route.stick = (0., 1.); hold_ms = 33 })

let test_step_takes_the_longer_axis _ =
  assert_that
    (Pan.step { east = 300.; north = -100. })
    (equal_to { Pan.east = 120.; north = 0. });
  assert_that
    (Pan.step { east = 100.; north = -100. })
    (equal_to { Pan.east = 0.; north = -80. });
  assert_that
    (Pan.step { east = -30.; north = 10. })
    (equal_to { Pan.east = -30.; north = 0. })

let () =
  run_test_tt_main
    ("map_pan"
    >::: [
           "exact stick" >:: test_exact_stick;
           "overshoot and drift" >:: test_overshoot_and_drift;
           "undershoot and drift" >:: test_undershoot_and_drift;
           "unread windows" >:: test_unread_windows;
           "no window reads" >:: test_no_window_reads;
           "short move" >:: test_short_move;
           "a wrong table entry" >:: test_wrong_table_entry;
           "already there" >:: test_already_there;
           "logs each pulse" >:: test_logs_each_pulse;
           "move without a window presses the route"
           >:: test_move_without_window_presses_the_route;
           "pulse of whole steps" >:: test_pulse_of_whole_steps;
           "step takes the longer axis" >:: test_step_takes_the_longer_axis;
         ])

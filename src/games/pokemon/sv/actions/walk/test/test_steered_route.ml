(* Sv_walk.Steered_route and Steer_ride on a fake console: a player that
   rides along the camera's heading while the left stick is held (dashing at
   Map_walk.dash_physics' speed with the stick clicked, else at the ride's),
   a camera the right stick turns at [rate] degrees per ms of full tilt, and
   exact minimap reads unless a test feeds wrong ones. *)

open OUnit2
open Matchers
module Leg = Stick_walk.Map_leg
module SR = Sv_walk.Steer_ride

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

type console = {
  mutable at : Leg.point;
  mutable heading : float;
  mutable clock : float;
  mutable queued : (float * Wire.command) list;  (** start, press *)
  mutable queue_end : float;
  mutable releases : int;
  mutable faces : int;
  mutable holds : int;
  mutable wrong_reads : Leg.point list;
  mutable battle_at : float option;
  mutable in_battle : bool;
  mutable trail : Leg.point list;
  mutable cooldowns : int list;
  rate : float;
}

let console ?(heading = 90.) ?battle_at ?(wrong_reads = []) at =
  {
    at;
    heading;
    clock = 0.;
    queued = [];
    queue_end = 0.;
    releases = 0;
    faces = 0;
    holds = 0;
    wrong_reads;
    battle_at;
    in_battle = false;
    trail = [ at ];
    cooldowns = [];
    rate = 0.06;
  }

let rad deg = deg *. Float.pi /. 180.
let step_ms = 10.

let move c ~speed ms =
  let d = speed *. ms /. 1000. in
  c.at <-
    {
      x = c.at.x +. (d *. Float.sin (rad c.heading));
      y = c.at.y -. (d *. Float.cos (rad c.heading));
    }

(* One 10 ms step of a held press. *)
let press_step c (cmd : Wire.command) =
  match cmd with
  | Press { left_stick = Some _; right_stick; buttons; _ } ->
      let rx =
        match right_stick with Some s -> fst (s :> float * float) | None -> 0.
      in
      c.heading <- c.heading +. (rx *. c.rate *. step_ms);
      let physics =
        if List.mem Wire.LStick buttons then Sv_walk.Map_walk.dash_physics
        else Sv_walk.Map_walk.ride_physics
      in
      move c ~speed:physics.speed step_ms
  | _ -> ()

let duration (cmd : Wire.command) =
  match cmd with
  | Press { hold_ms; cooldown_ms; _ } -> float_of_int (hold_ms + cooldown_ms)
  | Wait { wait_ms } -> float_of_int wait_ms

let battle_due c =
  match c.battle_at with Some t -> c.clock >= t | None -> false

let rec advance c t =
  if c.clock < t && not c.in_battle then (
    (match
       List.find_opt
         (fun (s, cmd) -> s <= c.clock && c.clock < s +. duration cmd)
         c.queued
     with
    | Some (_, cmd) -> press_step c cmd
    | None -> ());
    c.clock <- c.clock +. step_ms;
    c.trail <- c.at :: c.trail;
    if battle_due c then (
      c.in_battle <- true;
      c.battle_at <- None;
      c.queued <- [];
      c.queue_end <- c.clock);
    advance c t)
  else c.clock <- Float.max c.clock t

let queue c cs =
  List.iter
    (fun cmd ->
      (match cmd with
      | Wire.Press { cooldown_ms; _ } ->
          c.cooldowns <- cooldown_ms :: c.cooldowns
      | Wait _ -> ());
      let start = Float.max c.clock c.queue_end in
      c.queued <- c.queued @ [ (start, cmd) ];
      c.queue_end <- start +. duration cmd)
    cs

let read c =
  match c.wrong_reads with
  | p :: rest ->
      c.wrong_reads <- rest;
      Some p
  | [] -> Some c.at

let north_angle heading =
  let n = Float.rem (360. -. heading) 360. in
  rad (if n < 0. then n +. 360. else n)

let ride_steps c : SR.game_steps =
  {
    queue = queue c;
    wait_until = (fun t -> advance c t);
    submit =
      (fun cs ->
        advance c c.queue_end;
        c.releases <- c.releases + 1;
        c.queued <- [];
        c.clock <-
          c.clock +. List.fold_left (fun a cmd -> a +. duration cmd) 0. cs);
    read_position = (fun ~last:_ -> Ok (read c));
    read_north =
      (fun () -> if c.in_battle then None else Some (north_angle c.heading));
    overworld = (fun () -> not c.in_battle);
    now = (fun () -> c.clock);
    log = ignore;
  }

let map_steps c : Sv_walk.Map_walk.game_steps =
  {
    read_position = (fun ~last:_ -> Ok (read c));
    check_interrupt =
      (fun () ->
        if c.in_battle then (
          c.in_battle <- false;
          c.clock <- c.clock +. 20_000.;
          Ok Sv_walk.Map_walk.Battle_over)
        else Ok Continue);
    face =
      (fun ~heading_deg ->
        c.faces <- c.faces + 1;
        c.heading <- heading_deg;
        c.clock <- c.clock +. 1000.;
        Ok ());
    walk_forward =
      (fun ~hold_ms ->
        c.holds <- c.holds + 1;
        move c ~speed:Sv_walk.Map_walk.ride_physics.speed (float_of_int hold_ms);
        c.clock <- c.clock +. float_of_int hold_ms;
        hold_ms);
    read_on_map = (fun ~around:_ -> Ok c.at);
    wait_ms = (fun ms -> c.clock <- c.clock +. float_of_int ms);
    log = ignore;
  }

let waypoint i (x, y) : Leg.waypoint =
  { name = Printf.sprintf "road_%02d" i; pin = { x; y }; stop_radius = 8. }

(* Ten points east, 60 px apart, the road bending 10 px up and down. *)
let road =
  List.init 10 (fun i ->
      waypoint i (float_of_int ((i + 1) * 60), if i mod 2 = 0 then 10. else -10.))

let walk ?(dash_from_px = Some 100.) c waypoints =
  Sv_walk.Steered_route.walk_route (map_steps c)
    { steps = ride_steps c; dash_from_px }
    ~name:"test" ~by:Ride waypoints

let distance (a : Leg.point) (b : Leg.point) =
  Float.hypot (a.x -. b.x) (a.y -. b.y)

let last_pin points =
  (List.nth points (List.length points - 1) : Leg.waypoint).pin

let near_end c points =
  assert_that (distance c.at (last_pin points)) (le (module Float_order) 8.)

let test_ten_points_one_release _ =
  let c = console { x = 0.; y = 0. } in
  assert_that (walk c road) (is_ok_and_holds (equal_to ()));
  assert_that c.releases (equal_to 1);
  assert_that c.faces (equal_to 0);
  assert_that c.holds (equal_to 0);
  near_end c road

let test_stick_held_between_chunks _ =
  let c = console { x = 0.; y = 0. } in
  assert_that (walk c road) (is_ok_and_holds (equal_to ()));
  assert_that c.cooldowns (each (equal_to 0))

(* A 600 px dash takes at most 1.5 times the ideal: 600 px at the dash's 20
   px/s, 30 s. *)
let test_long_dash_pace _ =
  let points = [ waypoint 0 (600., 0.) ] in
  let c = console { x = 0.; y = 0. } in
  assert_that (walk c points) (is_ok_and_holds (equal_to ()));
  let ideal = 600. /. Sv_walk.Map_walk.dash_physics.speed *. 1000. in
  assert_that c.clock (le (module Float_order) (1.5 *. ideal));
  assert_that c.releases (equal_to 1);
  near_end c points

let max_off_road c =
  List.fold_left
    (fun m (p : Leg.point) -> Float.max m (Float.abs p.y))
    0. c.trail

(* The camera 20 deg off the road: it turns while riding, no stop to face. *)
let test_heading_converges_while_riding _ =
  let c = console ~heading:110. { x = 0.; y = 0. } in
  assert_that (walk c road) (is_ok_and_holds (equal_to ()));
  assert_that c.faces (equal_to 0);
  assert_that c.releases (equal_to 1);
  assert_that (max_off_road c) (le (module Float_order) 30.);
  near_end c road

(* A wild battle 8 s in: one release for it, the ride goes on from the road
   without a turn and without riding back to a point it passed. *)
let test_battle_resumes_from_nearest_segment _ =
  let c = console ~battle_at:8000. { x = 0.; y = 0. } in
  assert_that (walk c road) (is_ok_and_holds (equal_to ()));
  assert_that c.releases (equal_to 2);
  assert_that c.faces (equal_to 0);
  let xs = List.rev_map (fun (p : Leg.point) -> p.x) c.trail in
  let rec never_back best = function
    | x :: rest -> x >= best -. 2. && never_back (Float.max best x) rest
    | [] -> true
  in
  assert_that (never_back 0. xs) (equal_to true);
  near_end c road

(* Three reads in a row 70 px off the road (the minimap's icons): the
   ride keeps its heading, stops, reads and goes on; it never leaves the
   road. *)
let test_wrong_reads_do_not_steer _ =
  let off =
    List.init 3 (fun i ->
        ({ x = 100. +. (5. *. float_of_int i); y = 70. } : Leg.point))
  in
  let c = console { x = 0.; y = 0. } in
  let steps = ride_steps c in
  (* Two good reads first, then the wrong ones. *)
  let reads = ref 0 in
  let steps =
    {
      steps with
      read_position =
        (fun ~last ->
          incr reads;
          if !reads > 2 && c.wrong_reads = [] && !reads < 6 then
            c.wrong_reads <- off;
          steps.read_position ~last);
    }
  in
  let res =
    Sv_walk.Steered_route.walk_route (map_steps c)
      { steps; dash_from_px = None }
      ~name:"test" ~by:Ride road
  in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that (max_off_road c) (le (module Float_order) 15.);
  assert_that c.releases (ge (module Int_order) 2);
  near_end c road

let () =
  run_test_tt_main
    ("Sv_walk.Steered_route"
    >::: [
           "a 10-point route rides in one hold, released at the end"
           >:: test_ten_points_one_release;
           "the stick stays held between chunks"
           >:: test_stick_held_between_chunks;
           "a 600 px dash takes at most 1.5 times the ideal"
           >:: test_long_dash_pace;
           "a camera 20 deg off turns while riding"
           >:: test_heading_converges_while_riding;
           "after a wild battle the ride resumes from the nearest segment"
           >:: test_battle_resumes_from_nearest_segment;
           "wrong reads in a row do not steer the ride"
           >:: test_wrong_reads_do_not_steer;
         ])

(* Run 99.55-3 (2026-12-16): 8.8 s into the rock-spot walk a Girafarig ahead
   left showed its "!" just as the recording turned the camera left; the walk
   ran from it 90 then 80 degrees right and turned back, and the user saw the
   way back run over the line at about 15.5 s and on to a ledge. The user: "even
   without vision, just based on your hand input, you would know that movement
   is gonna overshoot -- without collision we should be able to construct our
   movement/position perfectly, it's just merging the vectors?"

   The plan's own sticks, walked on open ground by the real walk code with a
   charger placed 2 s ahead left of where the recording is at 8.8 s: the walk
   must run from it and come back onto the recording's path, without crossing to
   its other side and staying on it, within [most_far] s of running. With the
   pose integrated from the commanded turns only (sv-keyframe-pin) the walk
   believed itself back on the line while 0.7-2.3 s off it. *)
open OUnit2
module World = Sv_meadow_sim.Meadow_world
module Run = Sv_meadow_sim.Meadow_run
module Scene = Sv_meadow_sim.Meadow_scene
module Path = Sv_walk.Recorded_path

let leg =
  List.find
    (fun (l : Run.leg) -> l.name = "to_rock_spot")
    (Scene.legs_of_json
       (Yojson.Basic.from_file
          "../../programs/autostory/plans/99.55-area-zero-rock-spot-keyframe.plan.json"))

let herd_colour : World.kind -> float = function
  | Herd -> 0.9
  | Companion | Item -> 0.01
  | Pale -> 0.

let world ?(things = []) seed =
  World.make ~herd_colour
    ~rng:(Random.State.make [| seed; 99553 |])
    ~hazards:[] things

(* The recording's own path in the meadow: the leg walked with nothing in it.
   The simulator's frame is x east, y north, heading 0 north; the path's is
   x ahead, y right: north is ahead, east right. *)
let reference =
  let o = Run.play (world 0) ~avoid:false [ leg ] in
  List.map (fun (v : World.vec) -> (v.y, v.x)) o.trace

let noticed_at_ms = 8800.
let step_ms = 50.

(* Steps of 50 ms until the recording's camera turn at 8.8 s (353 ms) is done. *)
let after_turn = 8

(* Ahead-left of the recording at 8.8 s, just inside the 2 s it notices at:
   left of the way the recording heads once its camera turn there is done, as
   in run 3, so the walk runs from it to the right. *)
let charger_at seed =
  let i = int_of_float (noticed_at_ms /. step_ms) in
  let ax, ay = List.nth reference i
  and bx, by = List.nth reference (i + after_turn)
  and cx, cy = List.nth reference (i + after_turn + 4) in
  let h = Float.atan2 (cy -. by) (cx -. bx) in
  let rng = Random.State.make [| seed; 7 |] in
  let j () = Random.State.float rng 0.1 -. 0.05 in
  let ahead = 1.5 +. j () and left = 1.3 +. j () in
  let x = ax +. (ahead *. cos h) +. (left *. sin h)
  and y = ay +. (ahead *. sin h) -. (left *. cos h) in
  ({ World.x = y; y = x }, Float.atan2 (ay -. y) (ax -. x))

let charger seed =
  let at, facing_rad = charger_at seed in
  World.thing "girafarig-run-3" Herd at
    ~facing:(facing_rad *. 180. /. Float.pi)
    ~notice:
      {
        range = 2.0;
        half_cone = 35.;
        around = 1.0;
        charge_speed = 1.0;
        charge_ms = 1500.;
      }

type walked = {
  battle : bool;
  max_turn : float;
  escape : float;  (** the farthest off the path on the side run to, s *)
  far : float;  (** the farthest on the other side once it ran, s *)
  settled : float;  (** the farthest off the path after [settled_ms], s *)
  trace : (float * float) list;
  at : World.vec;
}

(* The recording's path in the meadow, and how far from it the walk's own
   integration of the sticks puts it, with the simulator's camera (its turn
   rate, after a 60 ms dead time each press). *)
let real = Path.of_points reference

let sim_yaw : Sv_rules.camera_yaw =
  {
    standing = World.fitted.turn_deg_per_ms;
    running = World.fitted.turn_deg_per_ms;
    dead_ms = 60.;
  }

let reference_off =
  let o = Path.of_moves ~yaw:sim_yaw leg.moves in
  List.fold_left
    (fun m i ->
      let p = Path.point_at o (float_of_int i /. 10.) in
      Float.max m (Float.abs (Path.place real p).across))
    0. (List.init 400 Fun.id)

(* By this time the walk is back on the path, 11 s after the "!". *)
let settled_ms = 20000.

(* The walk has run from the charger once this far off the path. *)
let escaped = 0.3

let walk seed =
  let c = charger seed in
  let o = Run.play (world ~things:[ c ] seed) ~avoid:true [ leg ] in
  let trace = List.map (fun (v : World.vec) -> (v.y, v.x)) o.trace in
  let across = List.map (fun p -> (Path.place real p).across) trace in
  let rec from_escape = function
    | a :: rest when Float.abs a < escaped -> from_escape rest
    | l -> l
  in
  let escape = from_escape across in
  let side = match escape with a :: _ -> Float.copy_sign 1. a | [] -> 1. in
  {
    battle = o.battles <> [];
    max_turn = o.steering.max_turn;
    escape = List.fold_left (fun m a -> Float.max m (side *. a)) 0. escape;
    far = List.fold_left (fun m a -> Float.max m (-.side *. a)) 0. escape;
    settled =
      List.fold_left
        (fun m a -> Float.max m (Float.abs a))
        0.
        (List.filteri
           (fun i _ -> float_of_int i *. step_ms >= settled_ms)
           across);
    trace;
    at = c.at;
  }

let keep_trace w =
  match Sys.getenv_opt "MEADOW_SIM_TRACE" with
  | Some dir ->
      let write name pts =
        let oc = open_out (Filename.concat dir name) in
        List.iter (fun (x, y) -> Printf.fprintf oc "%f %f\n" x y) pts;
        close_out oc
      in
      write "reference.txt" reference;
      write "walk.txt" w.trace;
      write "charger.txt" [ (w.at.y, w.at.x) ]
  | None -> ()

let seeds = 20
let most_far = 0.3

let test_charger_return _ =
  let runs = List.init seeds walk in
  keep_trace (List.hd runs);
  let worst f = List.fold_left (fun m w -> Float.max m (f w)) 0. runs in
  let battles = List.length (List.filter (fun w -> w.battle) runs) in
  Printf.printf
    "run-3 integrated path off the simulated recording: %.2f s at most\n"
    reference_off;
  Printf.printf
    "run-3 charger: battles %d/%d | max turn %.0f deg | max off the path %.2f \
     s (the escape) | max on the far side after it %.2f s | max off the path \
     after 20 s %.2f s\n"
    battles seeds
    (worst (fun w -> w.max_turn))
    (worst (fun w -> w.escape))
    (worst (fun w -> w.far))
    (worst (fun w -> w.settled));
  assert_equal ~printer:string_of_int 0 battles;
  assert_bool "every walk ran from the charger"
    (List.for_all (fun w -> w.escape >= escaped) runs);
  assert_bool
    (Printf.sprintf "the way back crossed the path by %.2f s"
       (worst (fun w -> w.far)))
    (worst (fun w -> w.far) <= most_far);
  assert_bool
    (Printf.sprintf "off the path by %.2f s after 20 s"
       (worst (fun w -> w.settled)))
    (worst (fun w -> w.settled) <= most_far)

let () =
  run_test_tt_main
    ("sv meadow charger return" >::: [ "run 3" >:: test_charger_return ])

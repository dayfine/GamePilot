(* Plan 99.56's walk to the rock spot with its key frames read as the console
   reads them (Meadow_keyframe: each picture a pose on the plane, the fit
   worked out from the true camera, a reading every 250 ms that reaches the
   walk 0.8 s after its frame): the recording's sticks, steered back onto the
   waypoint pictures' headings and stopped by the spot's key-frame end. The
   camera starts off the recording's heading by up to 8 degrees either way
   (the console's turns are never exact); the player's speed as recorded (a
   slower walk runs out of sticks before the spot whatever its heading) and no
   battles. Run 99.56-1 (2026-12-16) swung its heading both ways on readings
   from before its last tap and ended far off: no steered walk may end more
   than 2.5 s from the spot, and the steered walk must arrive (within 1.5 s, no
   fall, the key frames reached) more often than the same walk unsteered. *)
open OUnit2
module World = Sv_meadow_sim.Meadow_world
module Run = Sv_meadow_sim.Meadow_run
module Scene = Sv_meadow_sim.Meadow_scene
module Pictures = Sv_meadow_sim.Meadow_pictures
module Walk = Sv_rules.Walk_args

let plan_json =
  Yojson.Basic.from_file
    "../../programs/autostory/plans/99.56-area-zero-rock-spot-keyframe-steer.plan.json"

let plane =
  Scene.plane_of_json
    (Yojson.Basic.from_file
       "../../programs/autostory/planes/area-zero-station-1-to-2.plane.json")

let walk_args =
  let open Yojson.Basic.Util in
  let event =
    List.find
      (fun e -> e |> member "id" |> to_string = "to_rock_spot")
      (plan_json |> member "checkpoint" |> member "events" |> to_list)
  in
  match
    ( Sv_plan_format.action_of_plan ~game:"sv" "walk",
      Yojson.Safe.from_string (Yojson.Basic.to_string (member "args" event)) )
  with
  | Some read, `Assoc args -> (
      match read ~where:"to_rock_spot." args with
      | Ok (Sv_rules.Action.Move (Walk w)) -> w
      | Ok _ -> failwith "not a walk"
      | Error e -> failwith e)
  | _ -> failwith "no walk decoder"

let steer = Option.get walk_args.keyframe_steer

let replay =
  List.find
    (fun (l : Run.leg) -> l.name = "to_rock_spot")
    (Scene.legs_of_json plan_json)

let herd_colour : World.kind -> float = function
  | Herd -> 0.9
  | Companion | Item -> 0.01
  | Pale -> 0.

let console_cam =
  { World.fitted with turn_deg_per_ms = 0.079; press_dead_ms = 0. }

let yaw : Sv_rules.camera_yaw =
  {
    standing = console_cam.turn_deg_per_ms;
    running = console_cam.turn_deg_per_ms;
    dead_ms = console_cam.press_dead_ms;
  }

let step_ms = 50.

(* The recording walked once on the plane with nothing in the way. *)
let clean =
  let w =
    World.make ~cam:console_cam ~herd_colour
      ~rng:(Random.State.make [| 0 |])
      ~hazards:[] []
  in
  Array.of_list (Run.play w ~avoid:false [ replay ]).trace

let recording : Pictures.recording =
  {
    place =
      (fun ms ->
        clean.(max 0
                 (min (Array.length clean - 1) (int_of_float (ms /. step_ms)))));
    camera =
      (fun ms ->
        Sv_walk.Recorded_path.camera_turn ~yaw replay.moves ~from_ms:0.
          ~to_ms:ms);
  }

let total_ms = float_of_int (Sv_walk.Timed_sticks.total_ms replay.moves)

(* The sim's spot is where the recording ends, on open ground: its sticks
   reckoned on the plane end 4.75 s from the plane's rock spot, which runs
   calibrated, so the plane's hazards do not lie along its path. *)
let spot = clean.(Array.length clean - 1)

let pictures =
  Pictures.rock_spot recording steer ~spot ~heading:(recording.camera total_ms)

let seeds = 50
let near = 1.5
let off_deg = 8.
let jitter rng spread = (Random.State.float rng 2. -. 1.) *. spread

let world seed =
  let rng = Random.State.make [| seed; 9956 |] in
  World.make ~cam:console_cam ~camera:(jitter rng off_deg) ~herd_colour ~rng
    ~hazards:[] []

type walked = { arrived : bool; off : float; failure : string option }

let walk ~steered seed =
  let leg =
    {
      replay with
      keyframe = walk_args.keyframe;
      steer = (if steered then Some steer else None);
    }
  in
  let o = Run.play (world seed) ~avoid:true ~pictures [ leg ] in
  let off = World.distance o.ended spot in
  if Sys.getenv_opt "KF_DEBUG" <> None then
    Printf.printf
      "seed %d steered %b: off %.2f at (%.1f, %.1f) ran %.0f ms wedged %.0f \
       fell %s failure %s\n"
      seed steered off o.ended.x o.ended.y o.ran_ms o.wedged_ms
      (Option.value o.fell ~default:"-")
      (Option.value o.failure ~default:"-");
  {
    arrived = Option.is_none o.fell && Option.is_none o.failure && off <= near;
    off;
    failure = o.failure;
  }

let worst runs = List.fold_left (fun m w -> Float.max m w.off) 0. runs

let summary name runs =
  let n = List.length (List.filter (fun w -> w.arrived) runs)
  and failed = List.length (List.filter (fun w -> w.failure <> None) runs) in
  let offs = List.sort compare (List.map (fun w -> w.off) runs) in
  Printf.printf
    "99.56 %s: arrived %d/%d, failed %d, off the spot median %.2f s, p90 %.2f \
     s, worst %.2f s\n"
    name n seeds failed
    (List.nth offs (seeds / 2))
    (List.nth offs (seeds * 9 / 10))
    (List.nth offs (seeds - 1));
  n

(* The old rule (15aee90a3: the whole error tapped on every reading once the
   last tap settled) ended 9.7 s off at p90 and 12 s at worst: no walk may end
   farther than this. *)
let most_off = 2.5

let test_steered _ =
  Printf.printf "clean recording ends %.2f s from the plane's rock spot\n"
    (World.distance spot (List.assoc "rock-item-spot" plane.waypoints));
  let runs = List.init seeds (walk ~steered:true) in
  let steered = summary "steered" runs
  and unsteered = summary "unsteered" (List.init seeds (walk ~steered:false)) in
  assert_bool
    (Printf.sprintf "a steered walk ended %.2f s off" (worst runs))
    (worst runs <= most_off);
  assert_bool "steering does better than none" (steered > unsteered)

let () =
  run_test_tt_main
    ("sv meadow keyframe" >::: [ "99.56 steered to the spot" >:: test_steered ])

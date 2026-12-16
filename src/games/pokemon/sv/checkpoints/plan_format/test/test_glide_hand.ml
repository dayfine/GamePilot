(* Each glide of 15.03-15.10 against the hand drive it was read from
   (glaseado_hand_glides.json): the hand's raw timed_sticks, decoded as the walk
   the plans used to replay, and the plan's glide event are reduced to the same
   timeline, the B presses' starts, the length, and the track the glide flies.

   The track is dead reckoning: every 50 ms the glide moves one step along its
   heading, the camera's compass heading plus the stick's angle, while the stick
   is tilted past half; the glide's speed is taken as constant. The hand's
   camera is the one its frames show ([camera]); the event's stays at its face.

   Deliberate differences, which the checks allow for: the hand turned the
   lamp glide with camera taps, the event with the stick alone; the hand's
   stick wavered by up to 40 deg around its line, the event holds it straight;
   the hand pressed a third B in the corner glide, the event two; the hand's B
   presses ran 97 to 193 ms, the event's are 140 and 100. A glide whose face
   was turned after console runs ([console_turn_deg], the corner's 6 deg) is
   checked against the hand's track turned as much. *)

open OUnit2
module Glide = Sv_rules.Glide
module Walk = Sv_rules.Walk_args

let plans_dir = "../../../programs/autostory/plans/"
let read_json path = Yojson.Safe.from_file path
let fail fmt = Printf.ksprintf assert_failure fmt

let args_of = function
  | `Assoc args -> args
  | _ -> fail "args are not an object"

let decode kind args =
  match Sv_plan_format.action_of_plan ~game:"sv" kind with
  | None -> fail "%s is not an SV event kind" kind
  | Some read -> (
      match read ~where:"" (args_of args) with
      | Ok action -> action
      | Error e -> fail "%s" e)

(* The plan's event [id]'s args. *)
let event_args ~plan ~id =
  let open Yojson.Safe.Util in
  let events =
    read_json (plans_dir ^ plan ^ ".plan.json")
    |> member "checkpoint" |> member "events" |> to_list
  in
  match List.find_opt (fun e -> member "id" e = `String id) events with
  | Some e -> member "args" e
  | None -> fail "%s has no event %s" plan id

let glide_moves ~plan ~id =
  match decode "glide" (event_args ~plan ~id) with
  | Sv_rules.Action.Move (Glide g) -> (g, Glide.moves g)
  | _ -> fail "%s.%s is not a glide" plan id

let hand_moves timed_sticks =
  match
    decode "walk"
      (`Assoc [ ("by", `String "ride"); ("timed_sticks", timed_sticks) ])
  with
  | Sv_rules.Action.Move (Walk { path = Timed_sticks moves; _ }) -> moves
  | _ -> fail "the hand's sticks are not a timed walk"

(* Each move with its start: (start_ms, move). *)
let timed (moves : Walk.stick_move list) =
  let _, acc =
    List.fold_left
      (fun (t, acc) (m : Walk.stick_move) -> (t + m.hold_ms, (t, m) :: acc))
      (0, []) moves
  in
  List.rev acc

let total moves =
  List.fold_left (fun a (m : Walk.stick_move) -> a + m.hold_ms) 0 moves

(* Starts of the B presses, back-to-back jump moves counted as one. *)
let press_starts moves =
  let _, acc =
    List.fold_left
      (fun (was_down, acc) (t, (m : Walk.stick_move)) ->
        (m.jump, if m.jump && not was_down then t :: acc else acc))
      (false, []) (timed moves)
  in
  List.rev acc

(* The compass heading [camera] ([[ms, deg]], straight between points) shows
   at [t]. *)
let camera_at camera t =
  let rec go = function
    | (a, ha) :: ((b, hb) :: _ as rest) ->
        if t <= a then ha
        else if t < b then ha +. ((hb -. ha) *. float (t - a) /. float (b - a))
        else go rest
    | [ (_, h) ] -> h
    | [] -> 0.
  in
  go camera

let min_tilt = 0.5
let deg = Float.pi /. 180.

(* The glide's heading at [t], or [None] when the stick is near centre. *)
let heading ~camera moves t =
  List.find_map
    (fun (s, (m : Walk.stick_move)) ->
      if t >= s && t < s + m.hold_ms then
        Some
          (if Float.hypot m.x m.y < min_tilt then None
           else Some (camera_at camera t +. (Float.atan2 m.x m.y /. deg)))
      else None)
    (timed moves)
  |> Option.join

let step_ms = 50

(* The dead-reckoned track, a point (east, north) every step, in steps of
   flight. *)
let track ~camera moves =
  let rec go t (x, y) acc =
    if t >= total moves then List.rev acc
    else
      let x, y =
        match heading ~camera moves t with
        | None -> (x, y)
        | Some h -> (x +. Float.sin (h *. deg), y +. Float.cos (h *. deg))
      in
      go (t + step_ms) (x, y) ((x, y) :: acc)
  in
  go 0 (0., 0.) []

(* The farthest the event's track strays from the hand's, as a share of the
   hand's whole flight. *)
let worst_gap ~hand ~event =
  let length =
    match List.rev hand with (x, y) :: _ -> Float.hypot x y | [] -> 1.
  in
  List.fold_left2
    (fun w (ax, ay) (bx, by) -> Float.max w (Float.hypot (ax -. bx) (ay -. by)))
    0. hand event
  /. length

type case = {
  name : string;
  plan : string;
  event : string;
  camera : (int * float) list;
  sticks : Yojson.Safe.t;
}

(* The hand's camera turned by the case's console correction. *)
let turned_camera ~deg camera = List.map (fun (t, h) -> (t, h +. deg)) camera

let cases () =
  let open Yojson.Safe.Util in
  let point p =
    match to_list p with
    | [ t; h ] -> (to_int t, to_number h)
    | _ -> fail "a camera point is not [ms, deg]"
  in
  read_json "glaseado_hand_glides.json"
  |> member "glides" |> to_list
  |> List.map (fun g ->
         {
           name = member "name" g |> to_string;
           plan = member "plan" g |> to_string;
           event = member "event" g |> to_string;
           camera =
             member "camera" g |> to_list |> List.map point
             |> turned_camera
                  ~deg:
                    (match member "console_turn_deg" g with
                    | `Null -> 0.
                    | d -> to_number d);
           sticks = member "timed_sticks" g;
         })

let max_press_gap_ms = 20
let max_track_gap = 0.04

let same_presses c _ =
  let _, built = glide_moves ~plan:c.plan ~id:c.event in
  let hand = press_starts (hand_moves c.sticks) in
  match (press_starts built, hand) with
  | [ jump; opens ], hand_jump :: hand_open :: _ ->
      assert_bool
        (Printf.sprintf "jump at %d, hand at %d" jump hand_jump)
        (abs (jump - hand_jump) <= max_press_gap_ms);
      assert_bool
        (Printf.sprintf "glider at %d, hand at %d" opens hand_open)
        (abs (opens - hand_open) <= max_press_gap_ms)
  | built, _ -> fail "%d presses built, want 2" (List.length built)

let same_length c _ =
  let _, built = glide_moves ~plan:c.plan ~id:c.event in
  assert_equal ~printer:string_of_int
    (total (hand_moves c.sticks))
    (total built)

let same_track c _ =
  let g, built = glide_moves ~plan:c.plan ~id:c.event in
  let gap =
    worst_gap
      ~hand:(track ~camera:c.camera (hand_moves c.sticks))
      ~event:(track ~camera:[ (0, g.face_deg) ] built)
  in
  assert_bool
    (Printf.sprintf "the track strays %.1f%% of the flight from the hand's"
       (100. *. gap))
    (gap <= max_track_gap)

let tests c =
  [
    c.name ^ ": the hand's first two B presses" >:: same_presses c;
    c.name ^ ": as long as the hand's" >:: same_length c;
    c.name ^ ": flies the hand's track" >:: same_track c;
  ]

let () =
  run_test_tt_main
    ("SV glide against its hand drive" >::: List.concat_map tests (cases ()))

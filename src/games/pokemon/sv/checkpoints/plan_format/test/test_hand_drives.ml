(* A recorded hand drive (a walk's "timed_sticks") collapsed to a few moves:
   proof that the collapse moves the sticks as the recording did, within a
   stated tolerance. hand_drives_as_recorded/ keeps each walk's args as
   recorded. Both sticks are integrated over time (tilt x ms, each axis): the
   collapsed walk must take the same time, press dash and jump at the same
   moments, end within [end_gap] of the recording, and never stray further than
   [path_gap] from it at any moment. *)

open OUnit2
open Matchers
module Walk_args = Sv_rules.Walk_args

let where = "f: checkpoint.events[0].args."
let ( let* ) = Result.bind

let timed_sticks = function
  | Sv_rules.Action.Move (Walk { path = Timed_sticks moves; _ }) -> Ok moves
  | _ -> Error "not a timed_sticks walk"

let decode fields =
  match Sv_plan_format.action_of_plan ~game:"sv" "walk" with
  | None -> Error "walk is not an SV event kind"
  | Some read -> Result.bind (read ~where fields) timed_sticks

let recorded id =
  match
    Yojson.Safe.from_file ("hand_drives_as_recorded/" ^ id ^ ".args.json")
  with
  | `Assoc fields -> decode fields
  | _ -> Error (id ^ ": the recorded args are not an object")

let plans = "../../../programs/autostory/plans/"

let collapsed (id, event_id) =
  let* plan = Sv_engine.Plan_decode.load (plans ^ id ^ ".plan.json") in
  match
    List.find_opt
      (fun (e : Sv_engine.Plan.event) -> e.id = event_id)
      plan.checkpoint.events
  with
  | Some { kind = Game a; _ } -> timed_sticks a
  | _ -> Error (id ^ ": no game event " ^ event_id)

(* Where both sticks have been pushed by time [t] ms: left x, left y, right x,
   right y, each the integral of tilt over time. *)
type point = { t : int; left : float * float; right : float * float }

let start = { t = 0; left = (0., 0.); right = (0., 0.) }

let after p (m : Walk_args.stick_move) =
  let ms = float_of_int m.hold_ms in
  let lx, ly = p.left and rx, ry = p.right and mrx, mry = m.right_stick in
  {
    t = p.t + m.hold_ms;
    left = (lx +. (m.x *. ms), ly +. (m.y *. ms));
    right = (rx +. (mrx *. ms), ry +. (mry *. ms));
  }

(* The point at the end of each move, the start first. *)
let points moves =
  List.rev
    (List.fold_left (fun acc m -> after (List.hd acc) m :: acc) [ start ] moves)

(* The position at time [t], moving straight between two points. *)
let at moves t =
  let ps = points moves in
  let lerp (a0, a1) (b0, b1) f =
    (a0 +. ((b0 -. a0) *. f), a1 +. ((b1 -. a1) *. f))
  in
  let rec find = function
    | a :: (b :: _ as rest) ->
        if t <= b.t then
          let f =
            if b.t = a.t then 0.
            else float_of_int (t - a.t) /. float_of_int (b.t - a.t)
          in
          (lerp a.left b.left f, lerp a.right b.right f)
        else find rest
    | [ last ] -> (last.left, last.right)
    | [] -> ((0., 0.), (0., 0.))
  in
  find ps

let gap (a0, a1) (b0, b1) = Float.hypot (a0 -. b0) (a1 -. b1)

(* When each dash and jump starts, in ms from the walk's start. *)
let presses moves =
  let _, acc =
    List.fold_left
      (fun (t, acc) (m : Walk_args.stick_move) ->
        let acc = if m.dash then (t, "dash") :: acc else acc in
        let acc = if m.jump then (t, "jump") :: acc else acc in
        (t + m.hold_ms, acc))
      (0, []) moves
  in
  List.rev acc

let total moves =
  List.fold_left (fun t (m : Walk_args.stick_move) -> t + m.hold_ms) 0 moves

(* How far a collapse may stray, in tilt x ms (100 = 100 ms at full tilt). *)
type tolerance = {
  left_end : float;
  left_path : float;
  right_end : float;
  right_path : float;
}

(* 18.01's drive (51 moves) as 12: its 0.08 s stick ramp folds into the camera
   turn, which spreads over 287 ms instead of 208 at the same integral (mid-turn
   73 apart, the end 0.5); the run is three moves at whole degrees, full tilt,
   where the recording held y at 1 with x wobbling: about 30 short at the end
   of a 3557 walk (under 1 %), 44 at most on the way. *)
let drive_1801 =
  { left_end = 40.; left_path = 50.; right_end = 5.; right_path = 80. }

(* 12.02's two ledge drives (38 -> 9 and 90 -> 13 moves), compressed by
   time-weighted RDP with jumps and the 258 ms camera turn pinned to the exact
   recorded timestamps. *)
let drive_1202_ledge_1 =
  { left_end = 10.; left_path = 40.; right_end = 1.; right_path = 1. }

let drive_1202_ledges_2_3 =
  { left_end = 10.; left_path = 50.; right_end = 1.; right_path = 25. }

let both (file, id, event_id) =
  match (recorded file, collapsed (id, event_id)) with
  | Ok old, Ok fresh -> (old, fresh)
  | Error e, _ | _, Error e -> assert_failure e

let times old fresh =
  List.sort_uniq compare (List.map (fun p -> p.t) (points old @ points fresh))

let same_drive (case, tol) _ =
  let old, fresh = both case in
  assert_that (total fresh) (equal_to ~printer:string_of_int (total old));
  let printer l =
    String.concat ", "
      (List.map (fun (t, w) -> Printf.sprintf "%s at %d" w t) l)
  in
  assert_that (presses fresh) (equal_to ~printer (presses old));
  let end_old = at old (total old) and end_fresh = at fresh (total fresh) in
  let worst f =
    List.fold_left
      (fun w t -> Float.max w (gap (f (at old t)) (f (at fresh t))))
      0. (times old fresh)
  in
  let gaps =
    [
      ("left end", gap (fst end_old) (fst end_fresh), tol.left_end);
      ("right end", gap (snd end_old) (snd end_fresh), tol.right_end);
      ("left path", worst fst, tol.left_path);
      ("right path", worst snd, tol.right_path);
    ]
  in
  let over = List.filter (fun (_, got, limit) -> got > limit) gaps in
  let printer l =
    String.concat ", "
      (List.map
         (fun (what, got, limit) ->
           Printf.sprintf "%s %.1f > %g" what got limit)
         l)
  in
  assert_that over (equal_to ~printer [])

let collapsed_drives =
  [
    ( ( "12.02-ride-to-alfornada-cavern.ride_over_ledge_1",
        "12.02-ride-to-alfornada-cavern",
        "ride_over_ledge_1" ),
      drive_1202_ledge_1 );
    ( ( "12.02-ride-to-alfornada-cavern.ride_over_ledges_2_3",
        "12.02-ride-to-alfornada-cavern",
        "ride_over_ledges_2_3" ),
      drive_1202_ledges_2_3 );
    ( ( "18.01-caph-base-call-grunt",
        "18.01-caph-base-call-grunt",
        "walk_to_call" ),
      drive_1801 );
  ]

let () =
  run_test_tt_main
    ("SV hand drives"
    >::: List.map
           (fun (((file, _, _), _) as c) ->
             file ^ ": the collapse drives as recorded" >:: same_drive c)
           collapsed_drives)

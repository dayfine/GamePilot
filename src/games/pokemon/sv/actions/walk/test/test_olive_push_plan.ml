(* Olive Roll's step as a Push_plan: heading 0 in the camera's frame, in
   fractions of the frame, with Olive Roll's thresholds. Over a grid of olive
   centres, Push_plan picks the move Olive Roll makes: align (strafe), walk up
   (an in-line approach) or push. Olive Roll is run through its own steps; the
   grid keeps off the exact thresholds and to small boxes (a box over 0.35 of
   the frame counts as close, which a centre cannot say). *)

open OUnit2
open Matchers
module Roll = Sv_walk.Olive_roll
module Plan = Screen_push.Push_plan

let box_at ~cx ~cy : Sv_readers.Olive_detector.box =
  let side = 0.1 in
  { x = cx -. (side /. 2.); y = cy -. (side /. 2.); w = side; h = side }

(* One read of the box, then nothing: a step Olive Roll ends at once on
   succeeds, a step that moves then finds no olive. *)
let steps box : Roll.game_steps =
  let reads = ref [ Some box ] in
  {
    read_olive =
      (fun () ->
        match !reads with
        | r :: rest ->
            reads := rest;
            r
        | [] -> None);
    read_overworld = (fun () -> true);
    face = (fun ~heading_deg:_ -> Ok ());
    submit = ignore;
    log = ignore;
  }

let roll_move ~cx ~cy =
  match Roll.align_to_olive (steps (box_at ~cx ~cy)) ~heading_deg:0. () with
  | Ok (Some _) -> (
      match Roll.walk_up_to_olive (steps (box_at ~cx ~cy)) () with
      | Ok (Roll.Walked 0) -> Plan.Push
      | _ -> Plan.Approach)
  | _ -> Plan.Align

(* Olive Roll: aligned within 0.025 of the middle, close below row 0.515. *)
let olive : Plan.t =
  {
    clearance_px = 0.;
    sidestep_back_px = Float.neg_infinity;
    sidestep_side_px = 0.;
    approach_inclusive = false;
    behind_slack_px = Float.infinity;
    aligned_px = 0.025;
    far_px = 0.;
    ms_per_px = 1.;
    shortest_ms = 0;
    longest_ms = 0;
    sidestep_ms = 0;
    push_ms = 0;
    settle_ms = 0;
    push_settle_ms = 0;
    sidestep_to = Away;
    approach = In_line;
  }

let plan_move ~cx ~cy =
  let player = { Screen_push.Screen_point.x = 0.5; y = 0.515 } in
  let m =
    Plan.next olive ~heading_deg:0. ~player
      { centre = { x = cx; y = cy }; radius = 0. }
  in
  m.kind

let test_same_moves _ =
  let grid = List.init 40 (fun i -> 0.303 +. (0.01 *. float_of_int i)) in
  let seen = Hashtbl.create 3 in
  List.iter
    (fun cx ->
      List.iter
        (fun cy ->
          let roll = roll_move ~cx ~cy in
          Hashtbl.replace seen roll ();
          assert_that (plan_move ~cx ~cy)
            (equal_to ~printer:Plan.kind_name
               ~msg:(Printf.sprintf "(%.3f, %.3f)" cx cy)
               roll))
        grid)
    grid;
  assert_that (Hashtbl.length seen) (equal_to ~printer:string_of_int 3)

let () =
  run_test_tt_main ("olive_push_plan" >::: [ "same moves" >:: test_same_moves ])

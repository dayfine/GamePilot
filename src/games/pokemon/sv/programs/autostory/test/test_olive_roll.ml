(* Sv_autostory.Olive_roll: unit tests with fake_game_steps covering PA radian
   conversion, alignment strafing, walk-up termination, stuck detection, and
   stop_on_no_minimap finish detection. *)

open OUnit2
open Matchers
module Roll = Sv_autostory.Olive_roll

let deg_eps = 0.1

let box_at ~cx ~cy ~w ~h : Sv_readers.Olive_detector.box =
  { x = cx -. (w *. 0.5); y = cy -. (h *. 0.5); w; h }

let show_push_outcome = function
  | Roll.Walked w -> Printf.sprintf "Walked %d" w
  | Roll.Course_finished -> "Course_finished"

let test_deg_of_pa_rad _ =
  assert_that (Roll.deg_of_pa_rad 6.0) (float_equal ~epsilon:deg_eps 16.2);
  assert_that (Roll.deg_of_pa_rad 4.69) (float_equal ~epsilon:deg_eps 91.3);
  assert_that (Roll.deg_of_pa_rad 5.95) (float_equal ~epsilon:deg_eps 19.1);
  assert_that (Roll.deg_of_pa_rad 1.327) (float_equal ~epsilon:deg_eps 284.0)

let fake_game_steps ?(overworld = fun () -> true) ~read_olive () :
    Roll.game_steps * Wire.command list ref =
  let sent = ref [] in
  let steps : Roll.game_steps =
    {
      read_olive;
      read_overworld = overworld;
      face = (fun ~heading_deg:_ -> Ok ());
      submit = (fun cs -> sent := !sent @ cs);
      log = ignore;
    }
  in
  (steps, sent)

let test_align_centers_olive _ =
  let reads =
    ref
      [
        Some (box_at ~cx:0.65 ~cy:0.45 ~w:0.1 ~h:0.15);
        Some (box_at ~cx:0.502 ~cy:0.45 ~w:0.1 ~h:0.15);
      ]
  in
  let read_olive () =
    match !reads with
    | x :: xs ->
        reads := xs;
        x
    | [] -> None
  in
  let steps, sent = fake_game_steps ~read_olive () in
  let res = Roll.align_to_olive steps ~heading_deg:19.1 () in
  assert_that res (is_ok_and_holds (is_some_and __));
  assert_that (List.length !sent) (gt (module Int_ord) 0)

let test_walk_up_reaches_target _ =
  let reads =
    ref
      [
        Some (box_at ~cx:0.5 ~cy:0.40 ~w:0.1 ~h:0.15);
        Some (box_at ~cx:0.5 ~cy:0.52 ~w:0.12 ~h:0.20);
      ]
  in
  let read_olive () =
    match !reads with
    | x :: xs ->
        reads := xs;
        x
    | [] -> None
  in
  let steps, _ = fake_game_steps ~read_olive () in
  let res = Roll.walk_up_to_olive steps () in
  assert_that res
    (is_ok_and_holds
       (matching ~msg:"Walked"
          (function Roll.Walked w -> Some w | Roll.Course_finished -> None)
          (gt (module Int_ord) 0)))

let test_stuck_after_three_pushes _ =
  let fixed = Some (box_at ~cx:0.5 ~cy:0.53 ~w:0.15 ~h:0.20) in
  let steps, _ = fake_game_steps ~read_olive:(fun () -> fixed) () in
  let res =
    Roll.push_olive_forward steps ~heading_deg:19.1 ~total_ms:2000 ~push_ms:600
      ()
  in
  assert_that res
    (is_error_and_holds
       (equal_to ~printer:Roll.fail_reason_to_string Roll.Olive_stuck))

let test_stop_on_no_minimap _ =
  let steps, _ =
    fake_game_steps ~overworld:(fun () -> false) ~read_olive:(fun () -> None) ()
  in
  let res =
    Roll.push_olive_forward steps ~stop_on_no_minimap:true ~heading_deg:16.2
      ~total_ms:2000 ~push_ms:600 ()
  in
  assert_that res
    (is_ok_and_holds (equal_to ~printer:show_push_outcome Roll.Course_finished))

let () =
  run_test_tt_main
    ("Olive_roll"
    >::: [
           "deg_of_pa_rad" >:: test_deg_of_pa_rad;
           "align centers olive" >:: test_align_centers_olive;
           "walk up reaches target" >:: test_walk_up_reaches_target;
           "stuck after three pushes" >:: test_stuck_after_three_pushes;
           "stop on no minimap" >:: test_stop_on_no_minimap;
         ])

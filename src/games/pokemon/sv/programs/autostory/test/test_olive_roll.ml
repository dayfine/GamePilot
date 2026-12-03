(* Sv_autostory.Olive_roll: unit tests with fake_game_steps covering PA radian
   conversion, alignment strafing, walk-up termination, stuck detection, and
   stop_on_no_minimap finish detection. *)

open OUnit2
module Roll = Sv_autostory.Olive_roll

let box_at ~cx ~cy ~w ~h : Sv_readers.Olive_detector.box =
  { x = cx -. (w *. 0.5); y = cy -. (h *. 0.5); w; h }

let assert_float expected actual =
  assert_bool
    (Printf.sprintf "expected %.2f, got %.2f" expected actual)
    (Float.abs (expected -. actual) < 0.1)

let test_deg_of_pa_rad _ =
  assert_float 16.2 (Roll.deg_of_pa_rad 6.0);
  assert_float 91.3 (Roll.deg_of_pa_rad 4.69);
  assert_float 19.1 (Roll.deg_of_pa_rad 5.95);
  assert_float 284.0 (Roll.deg_of_pa_rad 1.327)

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
  match Roll.align_to_olive steps ~heading_deg:19.1 () with
  | Ok (Some _) -> assert_bool "strafed" (List.length !sent > 0)
  | Ok None -> assert_failure "expected aligned box"
  | Error e -> assert_failure (Roll.fail_reason_to_string e)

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
  match Roll.walk_up_to_olive steps () with
  | Ok (Roll.Walked w) -> assert_bool "walked > 0" (w > 0)
  | Ok Roll.Course_finished -> assert_failure "unexpected finish"
  | Error e -> assert_failure (Roll.fail_reason_to_string e)

let test_stuck_after_three_pushes _ =
  let fixed = Some (box_at ~cx:0.5 ~cy:0.53 ~w:0.15 ~h:0.20) in
  let steps, _ = fake_game_steps ~read_olive:(fun () -> fixed) () in
  match
    Roll.push_olive_forward steps ~heading_deg:19.1 ~total_ms:2000 ~push_ms:600
      ()
  with
  | Error Roll.Olive_stuck -> ()
  | Error e ->
      assert_failure
        ("expected Olive_stuck, got " ^ Roll.fail_reason_to_string e)
  | Ok _ -> assert_failure "expected Olive_stuck"

let test_stop_on_no_minimap _ =
  let steps, _ =
    fake_game_steps ~overworld:(fun () -> false) ~read_olive:(fun () -> None) ()
  in
  match
    Roll.push_olive_forward steps ~stop_on_no_minimap:true ~heading_deg:16.2
      ~total_ms:2000 ~push_ms:600 ()
  with
  | Ok Roll.Course_finished -> ()
  | Ok (Roll.Walked _) -> assert_failure "expected Course_finished"
  | Error e -> assert_failure (Roll.fail_reason_to_string e)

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

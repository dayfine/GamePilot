(* Sv_walk.Dodge_sticks: recorded sticks turned around a sighted Pokémon and
   back, and gone on with after a battle. The fake game plays each batch frame
   by frame against a scripted meadow. *)
open OUnit2
open Matchers
module Dodge_sticks = Sv_walk.Dodge_sticks
module Walk = Sv_rules.Walk_args

let forward ms : Walk.stick_move =
  {
    x = 0.;
    y = 1.;
    right_stick = (0., 0.);
    hold_ms = ms;
    jump = false;
    dash = false;
  }

let frame_ms = 100.

(* A Pokémon whose feet show at this pixel: dead ahead, about 2.3 s off. *)
let ahead : Sv_readers.Meadow_pokemon.sighting =
  { x = 940.; y = 440.; w = 40.; h = 60.; grass = 0.8 }

(* A batch: its first press's sticks, how long it would run, and when it was
   sent. *)
type sent = {
  stick_x : float;
  stick_y : float;
  camera_y : float;
  ms : int;
  at : float;
}

let batch_ms cs =
  List.fold_left
    (fun a (c : Wire.command) ->
      match c with Press { hold_ms; _ } -> a + hold_ms | _ -> a)
    0 cs

let pair = function
  | Some s -> (s : Wire.stick :> float * float)
  | None -> (0., 0.)

let first_sticks cs =
  match (cs : Wire.command list) with
  | Press { left_stick; right_stick; _ } :: _ ->
      (pair left_stick, pair right_stick)
  | _ -> ((0., 0.), (0., 0.))

(* A "!" whose bar's centre is [x] pixels across the frame. *)
let mark_at x : Sv_readers.Alert_mark.mark =
  { x = x -. 8.; y = 300.; w = 16.; h = 60.; solid = 0.8; ring = 0.8 }

(* [seen t] and [marks t] are the Pokémon and the "!" that show at daemon time
   [t]; [battle_at] the time the battle menu comes up, once. *)
let fake ?battle_at ?(marks = fun _ -> []) ~seen () =
  let clock = ref 0. in
  let sent = ref [] in
  let battle = ref battle_at in
  let lines = ref [] in
  let race cs ~turn =
    let total = float_of_int (batch_ms cs) in
    let start = !clock in
    let (stick_x, stick_y), (_, camera_y) = first_sticks cs in
    sent :=
      { stick_x; stick_y; camera_y; ms = batch_ms cs; at = start } :: !sent;
    let rec frames () =
      if !clock -. start >= total then None
      else (
        clock := !clock +. frame_ms;
        match !battle with
        | Some at when !clock >= at ->
            battle := None;
            Some (Dodge_sticks.Battle { at_ms = !clock; heading_deg = None })
        | _ ->
            let seen : Dodge_sticks.seen =
              {
                pokemon = seen !clock;
                landmark = [];
                ground = None;
                marks = marks !clock;
                rocks = [];
              }
            in
            if turn ~t_ms:!clock seen then Some (Dodge_sticks.Turn !clock)
            else frames ())
    in
    frames ()
  in
  let steps : Dodge_sticks.game_steps =
    {
      race;
      check_interrupt = (fun () -> Ok Sv_walk.Map_walk.Battle_over);
      now = (fun () -> !clock);
      failed =
        (fun code detail ->
          { Engine_run.Failure.code; detail; repeats = false });
      log = (fun l -> lines := l :: !lines);
    }
  in
  (steps, (fun () -> List.rev !sent), fun () -> List.rev !lines)

let total sent = List.fold_left (fun a s -> a + s.ms) 0 sent

let nothing_in_view _ =
  let steps, sent, _ = fake ~seen:(fun _ -> []) () in
  assert_bool "played" (Result.is_ok (Dodge_sticks.play steps [ forward 3000 ]));
  assert_that (List.length (sent ())) (equal_to ~printer:string_of_int 1);
  assert_that (List.hd (sent ())).stick_x (equal_to ~printer:string_of_float 0.)

let turns_away_and_back _ =
  (* In view for the first second, then passed. *)
  let seen t = if t <= 1000. then [ ahead ] else [] in
  let steps, sent, lines = fake ~seen () in
  assert_bool "played" (Result.is_ok (Dodge_sticks.play steps [ forward 6000 ]));
  let xs = List.map (fun s -> s.stick_x) (sent ()) in
  assert_bool "a batch turned left" (List.exists (fun x -> x < -0.3) xs);
  (* Back by heading for the line's point 3 s on: a slight turn. *)
  assert_bool "a batch turned right, back to the line"
    (List.exists (fun x -> x > 0.1) xs);
  assert_that
    (List.nth xs (List.length xs - 1))
    (equal_to ~printer:string_of_float 0.);
  assert_bool "the turns are logged" (List.length (lines ()) >= 2)

let no_flutter _ =
  (* A sighting that shows on every other frame. *)
  let seen t =
    if int_of_float (t /. frame_ms) mod 2 = 0 then [ ahead ] else []
  in
  let steps, sent, _ = fake ~seen () in
  assert_bool "played" (Result.is_ok (Dodge_sticks.play steps [ forward 3000 ]));
  let rec gaps = function
    | a :: (b :: _ as rest) -> (b.at -. a.at) :: gaps rest
    | _ -> []
  in
  assert_bool "no turn held shorter than the least"
    (List.for_all (fun gap -> gap >= 300.) (gaps (sent ())))

let goes_on_after_a_battle _ =
  let steps, sent, lines = fake ~battle_at:1000. ~seen:(fun _ -> []) () in
  assert_bool "played" (Result.is_ok (Dodge_sticks.play steps [ forward 3000 ]));
  assert_that
    (List.map (fun s -> s.ms) (sent ()))
    (equal_to
       ~printer:(fun l -> String.concat "," (List.map string_of_int l))
       [ 3000; 2000 ]);
  assert_bool "said so"
    (List.exists
       (fun l ->
         l = "Pokémon dodging: going on after a wild battle, 2000 ms left.")
       (lines ()))

let time_is_kept _ =
  let seen t = if t <= 1000. then [ ahead ] else [] in
  let steps, sent, _ = fake ~seen () in
  ignore (Dodge_sticks.play steps [ forward 2000; forward 4000 ]);
  (* Each batch is the whole rest; the last one runs out. *)
  assert_bool "batches shrink"
    (let ms = List.map (fun s -> s.ms) (sent ()) in
     ms = List.sort (fun a b -> compare b a) ms && total (sent ()) >= 6000)

(* A "!" a little right of the way ahead from 1.0 s to 1.6 s: the stick goes
   hard left on the second frame that shows it, stays there about 2 s after the
   mark is gone, then comes back to the line. *)
let runs_from_a_mark _ =
  let marks t = if t >= 1000. && t <= 1600. then [ mark_at 1100. ] else [] in
  let steps, sent, lines = fake ~marks ~seen:(fun _ -> []) () in
  assert_bool "played" (Result.is_ok (Dodge_sticks.play steps [ forward 8000 ]));
  let batches = sent () in
  (match batches with
  | first :: fled :: _ ->
      assert_that first.ms (equal_to ~printer:string_of_int 8000);
      assert_bool "hard left" (fled.stick_x < -0.7);
      assert_bool "held about 2 s after the mark" (fled.ms >= 6000)
  | _ -> assert_failure "no turn");
  assert_bool "back to the line afterwards"
    (List.exists (fun s -> s.stick_x > 0.2) batches);
  assert_bool "said so"
    (List.exists
       (fun l -> List.mem "noticed" (String.split_on_char ' ' l))
       (lines ()))

(* A mark that shows on one frame only is nothing: the walk runs on. *)
let one_frame_of_a_mark_is_run_through _ =
  let marks t = if t = 1000. then [ mark_at 1100. ] else [] in
  let steps, sent, _ = fake ~marks ~seen:(fun _ -> []) () in
  assert_bool "played" (Result.is_ok (Dodge_sticks.play steps [ forward 4000 ]));
  assert_that (List.length (sent ())) (equal_to ~printer:string_of_int 1)

(* A Pokémon whose feet show at this pixel: beside the player, a little ahead
   and to the left, about 1 s of running off. *)
let beside_left : Sv_readers.Meadow_pokemon.sighting =
  { x = 600.; y = 640.; w = 60.; h = 80.; grass = 0.8 }

(* The Pokémon fled from still stands ahead-left when the battle is over: the
   walk goes on to the right of it, with no standing step. *)
let runs_from_the_pokemon_fled_from _ =
  let seen t = if t > 1000. && t <= 1400. then [ beside_left ] else [] in
  let steps, sent, _ = fake ~battle_at:1000. ~seen () in
  assert_bool "played" (Result.is_ok (Dodge_sticks.play steps [ forward 5000 ]));
  match sent () with
  | _ :: after :: fled :: _ ->
      assert_bool "moving at once" (after.stick_y > 0.5);
      assert_bool "then right, away from it" (fled.stick_x > 0.3);
      assert_bool "on the next frame" (fled.at -. after.at <= 2. *. frame_ms)
  | _ -> assert_failure "no turn after the battle"

(* In lanes mode the camera goes back to the top pitch while the walk runs. *)
let no_standing_after_a_battle_in_lanes _ =
  let steps, sent, _ = fake ~battle_at:1000. ~seen:(fun _ -> []) () in
  assert_bool "played"
    (Result.is_ok (Dodge_sticks.play steps ~lanes:true [ forward 3000 ]));
  match sent () with
  | [ _; after ] ->
      assert_bool "running" (after.stick_y > 0.9);
      assert_bool "camera going up" (after.camera_y < -0.9);
      assert_that after.ms (equal_to ~printer:string_of_int 2000)
  | l -> assert_failure (Printf.sprintf "%d batches" (List.length l))

let () =
  run_test_tt_main
    ("dodge_sticks"
    >::: [
           "nothing in view: one batch, straight" >:: nothing_in_view;
           "a Pokémon ahead: away, then back" >:: turns_away_and_back;
           "a flickering sighting does not flutter the stick" >:: no_flutter;
           "a battle: the time left goes on" >:: goes_on_after_a_battle;
           "the rest is replayed after each turn" >:: time_is_kept;
           "a mark near the way ahead is run from" >:: runs_from_a_mark;
           "one frame of a mark is run through"
           >:: one_frame_of_a_mark_is_run_through;
           "after a flee: away from the Pokémon fled from"
           >:: runs_from_the_pokemon_fled_from;
           "after a battle in lanes: no standing step"
           >:: no_standing_after_a_battle_in_lanes;
         ])

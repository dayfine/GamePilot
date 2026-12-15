(* Sv_walk.Berth_sticks: recorded sticks turned around a sighted Pokémon and
   back, and gone on with after a battle. The fake game plays each batch frame
   by frame against a scripted meadow. *)
open OUnit2
open Matchers
module Berth_sticks = Sv_walk.Berth_sticks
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

(* A batch: its first stick, how long it would run, and when it was sent. *)
type sent = { stick_x : float; ms : int; at : float }

let batch_ms cs =
  List.fold_left
    (fun a (c : Wire.command) ->
      match c with Press { hold_ms; _ } -> a + hold_ms | _ -> a)
    0 cs

let first_stick_x cs =
  match (cs : Wire.command list) with
  | Press { left_stick = Some s; _ } :: _ -> fst (s :> float * float)
  | _ -> 0.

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
    sent :=
      { stick_x = first_stick_x cs; ms = batch_ms cs; at = start } :: !sent;
    let rec frames () =
      if !clock -. start >= total then None
      else (
        clock := !clock +. frame_ms;
        match !battle with
        | Some at when !clock >= at ->
            battle := None;
            Some (Berth_sticks.Battle { at_ms = !clock; heading_deg = None })
        | _ ->
            let seen : Berth_sticks.seen =
              {
                pokemon = seen !clock;
                landmark = [];
                ground = None;
                marks = marks !clock;
              }
            in
            if turn ~t_ms:!clock seen then Some (Berth_sticks.Turn !clock)
            else frames ())
    in
    frames ()
  in
  let steps : Berth_sticks.game_steps =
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
  assert_bool "played" (Result.is_ok (Berth_sticks.play steps [ forward 3000 ]));
  assert_that (List.length (sent ())) (equal_to ~printer:string_of_int 1);
  assert_that (List.hd (sent ())).stick_x (equal_to ~printer:string_of_float 0.)

let turns_away_and_back _ =
  (* In view for the first second, then passed. *)
  let seen t = if t <= 1000. then [ ahead ] else [] in
  let steps, sent, lines = fake ~seen () in
  assert_bool "played" (Result.is_ok (Berth_sticks.play steps [ forward 6000 ]));
  let xs = List.map (fun s -> s.stick_x) (sent ()) in
  assert_bool "a batch turned left" (List.exists (fun x -> x < -0.3) xs);
  assert_bool "a batch turned right, back to the line"
    (List.exists (fun x -> x > 0.2) xs);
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
  assert_bool "played" (Result.is_ok (Berth_sticks.play steps [ forward 3000 ]));
  let rec gaps = function
    | a :: (b :: _ as rest) -> (b.at -. a.at) :: gaps rest
    | _ -> []
  in
  assert_bool "no turn held shorter than the least"
    (List.for_all (fun gap -> gap >= 300.) (gaps (sent ())))

let goes_on_after_a_battle _ =
  let steps, sent, lines = fake ~battle_at:1000. ~seen:(fun _ -> []) () in
  assert_bool "played" (Result.is_ok (Berth_sticks.play steps [ forward 3000 ]));
  assert_that
    (List.map (fun s -> s.ms) (sent ()))
    (equal_to
       ~printer:(fun l -> String.concat "," (List.map string_of_int l))
       [ 3000; 2000 ]);
  assert_bool "said so"
    (List.exists
       (fun l -> l = "wide berth: going on after a wild battle, 2000 ms left.")
       (lines ()))

let time_is_kept _ =
  let seen t = if t <= 1000. then [ ahead ] else [] in
  let steps, sent, _ = fake ~seen () in
  ignore (Berth_sticks.play steps [ forward 2000; forward 4000 ]);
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
  assert_bool "played" (Result.is_ok (Berth_sticks.play steps [ forward 8000 ]));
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

(* A mark far to the right: the walk runs on, and does not turn right. *)
let runs_past_a_mark_at_the_side _ =
  let marks t = if t >= 1000. && t <= 1600. then [ mark_at 1850. ] else [] in
  let steps, sent, _ = fake ~marks ~seen:(fun _ -> []) () in
  assert_bool "played" (Result.is_ok (Berth_sticks.play steps [ forward 4000 ]));
  assert_that (List.length (sent ())) (equal_to ~printer:string_of_int 1)

let () =
  run_test_tt_main
    ("berth_sticks"
    >::: [
           "nothing in view: one batch, straight" >:: nothing_in_view;
           "a Pokémon ahead: away, then back" >:: turns_away_and_back;
           "a flickering sighting does not flutter the stick" >:: no_flutter;
           "a battle: the time left goes on" >:: goes_on_after_a_battle;
           "the rest is replayed after each turn" >:: time_is_kept;
           "a mark near the way ahead is run from" >:: runs_from_a_mark;
           "a mark at the side is run past" >:: runs_past_a_mark_at_the_side;
         ])

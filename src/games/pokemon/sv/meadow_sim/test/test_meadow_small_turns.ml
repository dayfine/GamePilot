(* Small turns (the user, 2026-12-16): "to avoid something ahead you don't need
   to turn 90d, sometimes you only need to turn 15d, especially if we are
   avoiding a static object. and after turning we need to get back on track."
   One straight 10 s leg on open ground, a Pokémon standing still (it does not
   notice the player) ahead of it, walked by the real walk code: the walk must
   pass it with a small turn, stay near its line and end back on it. *)
open OUnit2
module World = Sv_meadow_sim.Meadow_world
module Run = Sv_meadow_sim.Meadow_run

let leg_ms = 10000

let leg : Run.leg =
  {
    name = "straight";
    moves =
      [
        {
          x = 0.;
          y = 1.;
          right_stick = (0., 0.);
          hold_ms = leg_ms;
          jump = false;
          dash = false;
        };
      ];
    steered = true;
    follow = None;
    keyframe = None;
    steer = None;
  }

let herd_colour : World.kind -> float = function
  | Herd -> 0.9
  | Companion | Item -> 0.01
  | Pale -> 0.

(* MEADOW_SIM_TRACE=dir keeps the first run's path and the Pokémon's place. *)
let keep_trace ~seed (at : World.vec) (o : Run.outcome) =
  match Sys.getenv_opt "MEADOW_SIM_TRACE" with
  | Some dir when seed = 0 ->
      let file = Printf.sprintf "%s/%.2f_%.2f.txt" dir at.x at.y in
      let oc = open_out file in
      List.iter
        (fun (v : World.vec) -> Printf.fprintf oc "%f %f\n" v.x v.y)
        o.trace;
      close_out oc
  | _ -> ()

let seeds = 30
let place_jitter = 0.05

type walked = {
  battle : bool;
  max_turn : float;
  max_off : float;  (** seconds of running off the leg's line *)
  end_off : float;  (** the end point from the leg's, across *)
}

let walk ~seed (at : World.vec) =
  let rng = Random.State.make [| seed; 20261216 |] in
  let j () = Random.State.float rng (2. *. place_jitter) -. place_jitter in
  let p = World.thing "standing" Herd { x = at.x +. j (); y = at.y +. j () } in
  let w = World.make ~herd_colour ~rng ~hazards:[] [ p ] in
  let o = Run.play w ~avoid:true [ leg ] in
  keep_trace ~seed p.at o;
  {
    battle = o.battles <> [];
    max_turn = o.steering.max_turn;
    max_off =
      List.fold_left
        (fun m (v : World.vec) -> Float.max m (Float.abs v.x))
        0. o.trace;
    end_off = Float.abs o.ended.x;
  }

let worst f l = List.fold_left (fun m w -> Float.max m (f w)) 0. l

let scene name at ~most_turn ~most_off ~most_end =
  name >:: fun _ ->
  let runs = List.init seeds (fun seed -> walk ~seed at) in
  let battles = List.length (List.filter (fun w -> w.battle) runs) in
  let turn = worst (fun w -> w.max_turn) runs
  and off = worst (fun w -> w.max_off) runs
  and end_off = worst (fun w -> w.end_off) runs in
  Printf.printf
    "%-24s battles %d/%d | max turn %3.0f deg | max off line %.2f s | end off \
     line %.2f s\n"
    name battles seeds turn off end_off;
  assert_equal ~printer:string_of_int 0 battles;
  assert_bool
    (Printf.sprintf "%s: max turn %.0f deg" name turn)
    (turn <= most_turn);
  assert_bool (Printf.sprintf "%s: max offset %.2f s" name off) (off <= most_off);
  assert_bool
    (Printf.sprintf "%s: end offset %.2f s" name end_off)
    (end_off <= most_end)

(* A Pokémon 1-2 degrees off the line 5-6 s ahead, or on it, is passed with a
   turn of 20 degrees at most and held no wider than the room a standing
   Pokémon is given (about 1.1 s from it, outside the 1 s it notices a player
   in any direction): turned 30 degrees and 1.8-2.1 s off the line before
   (2026-12-16). One a second to the side, which the line already passes, asks
   at most a slight turn: 20 degrees and 1 s off before. *)
let () =
  run_test_tt_main
    ("sv meadow small turns"
    >::: [
           scene "standing 1 deg right" { x = 0.1; y = 6. } ~most_turn:20.
             ~most_off:1.2 ~most_end:0.15;
           scene "standing 2 deg left" { x = -0.17; y = 5. } ~most_turn:20.
             ~most_off:1.2 ~most_end:0.15;
           scene "standing on the line" { x = 0.; y = 6. } ~most_turn:20.
             ~most_off:1.3 ~most_end:0.15;
           scene "standing 1 s to the side" { x = 1.; y = 5. } ~most_turn:10.
             ~most_off:0.3 ~most_end:0.1;
         ])

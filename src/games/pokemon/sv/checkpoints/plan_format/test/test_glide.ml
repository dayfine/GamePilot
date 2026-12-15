(* A plan's glide (Glide_decode, Sv_rules.Glide): the moves it builds hold
   exactly two B presses, the jump then the glider at open_ms, and last
   total_ms; the lamp glide's build does what the hand list did; turns point
   the stick from the face's camera and keep the two presses; malformed args
   are errors. No fakes: the args are JSON literals. *)

open OUnit2
module Glide = Sv_rules.Glide
module Walk = Sv_rules.Walk_args

let where = "f: checkpoint.events[0].args."

let decode text =
  match (Sv_plan_format.action_of_plan ~game:"sv" "glide", text) with
  | None, _ -> Error "glide is not an SV event kind"
  | Some read, text -> (
      match Yojson.Safe.from_string text with
      | `Assoc args -> (
          match read ~where args with
          | Ok (Sv_rules.Action.Move (Glide g)) -> Ok g
          | Ok _ -> Error "not a glide"
          | Error e -> Error e)
      | _ -> Error "args are not an object")

let glide_of text =
  match decode text with Ok g -> g | Error e -> assert_failure e

(* Each B press's start and length, from the moves' start. *)
let presses (moves : Walk.stick_move list) =
  let _, acc =
    List.fold_left
      (fun (t, acc) (m : Walk.stick_move) ->
        (t + m.hold_ms, if m.jump then (t, m.hold_ms) :: acc else acc))
      (0, []) moves
  in
  List.rev acc

let total moves =
  List.fold_left (fun a (m : Walk.stick_move) -> a + m.hold_ms) 0 moves

(* Forward held after the jump's move. *)
let forward_after_jump (moves : Walk.stick_move list) =
  let rec after = function
    | (m : Walk.stick_move) :: rest when m.jump -> rest
    | _ :: rest -> after rest
    | [] -> []
  in
  List.fold_left
    (fun a (m : Walk.stick_move) -> if m.y > 0. then a + m.hold_ms else a)
    0 (after moves)

let lamp = {|{"face": 142, "open_ms": 780, "total_ms": 12600}|}

let two_presses _ =
  let moves = Glide.moves (glide_of lamp) in
  assert_equal ~printer:[%show: (int * int) list]
    [ (Glide.default_pre_ms, Glide.jump_ms); (780, Glide.open_press_ms) ]
    (presses moves)

let lasts_total _ =
  assert_equal ~printer:string_of_int 12600
    (total (Glide.moves (glide_of lamp)))

let pre_ms_kept _ =
  let g =
    glide_of
      {|{"face": 64.8, "pre_ms": 112, "open_ms": 991, "total_ms": 17200}|}
  in
  assert_equal ~printer:[%show: (int * int) list]
    [ (112, Glide.jump_ms); (991, Glide.open_press_ms) ]
    (presses (Glide.moves g));
  assert_equal ~printer:string_of_int 17200 (total (Glide.moves g))

let walks_face_then_abort _ =
  let face, fly = Glide.walks (glide_of lamp) in
  assert_equal ~printer:Walk.to_string
    {
      Walk.default with
      by = Ride;
      path = Legs [ { angle_deg = 142.; walk_ms = 0 } ];
    }
    face;
  assert_bool "the glide fails on a wild battle" (fly.wild = Abort);
  assert_bool "the glide rides" (fly.by = Ride)

let stick (x, y, hold_ms, jump) : Walk.stick_move =
  { x; y; right_stick = (0., 0.); hold_ms; jump; dash = false }

(* The hand list of the lamp glide (99.87's probe): B at 92 and 780. *)
let hand_lamp =
  List.map stick
    [
      (0., 0., 92, false);
      (0., 0., 161, true);
      (0., 1., 527, false);
      (0., 1., 97, true);
      (0., 1., 11101, false);
    ]

let within ms a b = abs (a - b) <= ms

let lamp_as_hand_list _ =
  let built =
    Glide.moves
      (glide_of
         (Printf.sprintf {|{"face": 142, "open_ms": 780, "total_ms": %d}|}
            (total hand_lamp)))
  in
  let starts m = List.map fst (presses m) in
  assert_equal ~printer:string_of_int 2 (List.length (presses built));
  List.iter2
    (fun a b ->
      assert_bool (Printf.sprintf "B at %d, hand at %d" a b) (within 20 a b))
    (starts built) (starts hand_lamp);
  assert_bool "forward hold after the jump"
    (within 20 (forward_after_jump built) (forward_after_jump hand_lamp));
  assert_equal ~printer:string_of_int (total hand_lamp) (total built)

(* The stick at [t] ms into the moves. *)
let stick_at (moves : Walk.stick_move list) t =
  let rec go start = function
    | (m : Walk.stick_move) :: rest ->
        if t < start + m.hold_ms then (m.x, m.y)
        else go (start + m.hold_ms) rest
    | [] -> assert_failure (Printf.sprintf "no move at %d ms" t)
  in
  go 0 moves

let near (ex, ey) (x, y) =
  Float.abs (ex -. x) < 1e-9 && Float.abs (ey -. y) < 1e-9

let turned =
  {|{"face": 90, "open_ms": 780, "total_ms": 5000, "turns": [[500, 180], [800, 45]]}|}

let turns_point_the_stick _ =
  let moves = Glide.moves (glide_of turned) in
  let show (x, y) = Printf.sprintf "(%.3f, %.3f)" x y in
  let check t want =
    assert_equal ~cmp:near ~printer:show want (stick_at moves t)
  in
  check 200 (0., 1.);
  check 600 (1., 0.);
  check 850 (-.Float.sqrt 0.5, Float.sqrt 0.5);
  check 4999 (-.Float.sqrt 0.5, Float.sqrt 0.5)

let turns_keep_the_presses _ =
  let moves = Glide.moves (glide_of turned) in
  let merged =
    List.fold_left
      (fun acc (t, ms) ->
        match acc with
        | (t0, ms0) :: rest when t0 + ms0 = t -> (t0, ms0 + ms) :: rest
        | _ -> (t, ms) :: acc)
      [] (presses moves)
    |> List.rev
  in
  assert_equal ~printer:[%show: (int * int) list]
    [ (Glide.default_pre_ms, Glide.jump_ms); (780, Glide.open_press_ms) ]
    merged;
  assert_equal ~printer:string_of_int 5000 (total moves)

let no_turns_five_moves _ =
  assert_equal ~printer:string_of_int 5
    (List.length (Glide.moves (glide_of lamp)))

let refused text message _ =
  let printer = function Ok g -> Glide.to_string g | Error e -> e in
  assert_equal ~printer (Error (where ^ message)) (decode text)

let error_cases =
  [
    "missing face"
    >:: refused {|{"open_ms": 780, "total_ms": 12600}|} "face is missing.";
    "face out of range"
    >:: refused {|{"face": 360, "open_ms": 780, "total_ms": 12600}|}
          "face must be a compass heading in [0, 360).";
    "face not a number"
    >:: refused {|{"face": "north", "open_ms": 780, "total_ms": 12600}|}
          "face must be a number.";
    "missing open_ms"
    >:: refused {|{"face": 142, "total_ms": 12600}|} "open_ms is missing.";
    "open_ms at total_ms"
    >:: refused {|{"face": 142, "open_ms": 12600, "total_ms": 12600}|}
          "total_ms must be more than open_ms + 100.";
    "open_ms in the jump"
    >:: refused {|{"face": 142, "open_ms": 300, "total_ms": 12600}|}
          "open_ms must be at least 340 (pre_ms, the 140 ms jump, then 100 ms \
           with B up).";
    "negative pre_ms"
    >:: refused
          {|{"face": 142, "pre_ms": -1, "open_ms": 780, "total_ms": 12600}|}
          "pre_ms must be non-negative.";
    "turn out of order"
    >:: refused
          {|{"face": 142, "open_ms": 780, "total_ms": 12600, "turns": [[900, 100], [900, 90]]}|}
          "turns must come in time order, after pre_ms and before total_ms.";
    "turn at total_ms"
    >:: refused
          {|{"face": 142, "open_ms": 780, "total_ms": 12600, "turns": [[12600, 100]]}|}
          "turns must come in time order, after pre_ms and before total_ms.";
    "turn heading out of range"
    >:: refused
          {|{"face": 142, "open_ms": 780, "total_ms": 12600, "turns": [[900, 360]]}|}
          "each turn's heading must be a compass heading in [0, 360).";
    "turn not a pair"
    >:: refused
          {|{"face": 142, "open_ms": 780, "total_ms": 12600, "turns": [[900]]}|}
          "turns[0] must be [at_ms, heading].";
    "unknown field"
    >:: refused
          {|{"face": 142, "open_ms": 780, "total_ms": 12600, "jump_ms": 140}|}
          "jump_ms is not a known field.";
  ]

let () =
  run_test_tt_main
    ("SV glide"
    >::: [
           "two B presses: jump, then the glider at open_ms" >:: two_presses;
           "lasts total_ms" >:: lasts_total;
           "pre_ms moves the jump, not the glider" >:: pre_ms_kept;
           "turn, then a glide a battle fails" >:: walks_face_then_abort;
           "lamp glide as its hand list" >:: lamp_as_hand_list;
           "no turns: the five moves" >:: no_turns_five_moves;
           "turns point the stick from the face" >:: turns_point_the_stick;
           "turns keep the two presses" >:: turns_keep_the_presses;
         ]
         @ error_cases)

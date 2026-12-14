(* A plan's glide (Glide_decode, Sv_rules.Glide): the moves it builds hold
   exactly two B presses, the jump then the glider at open_ms, and last
   total_ms; the lamp glide's build does what the hand list did; malformed args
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
          | Ok (Sv_rules.Action.Glide g) -> Ok g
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
         ]
         @ error_cases)

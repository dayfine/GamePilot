open Json_fields

type json = Yojson.Safe.t

type button =
  | A
  | B
  | Select
  | Start
  | Right
  | Left
  | Up
  | Down
  | R
  | L
  | Home
  | X
  | Y
  | ZL
  | ZR
  | Plus
  | Minus
  | LStick
  | RStick

let all_buttons =
  [
    A;
    B;
    Select;
    Start;
    Right;
    Left;
    Up;
    Down;
    R;
    L;
    Home;
    X;
    Y;
    ZL;
    ZR;
    Plus;
    Minus;
    LStick;
    RStick;
  ]

let string_of_button = function
  | A -> "A"
  | B -> "B"
  | Select -> "Select"
  | Start -> "Start"
  | Right -> "Right"
  | Left -> "Left"
  | Up -> "Up"
  | Down -> "Down"
  | R -> "R"
  | L -> "L"
  | Home -> "Home"
  | X -> "X"
  | Y -> "Y"
  | ZL -> "ZL"
  | ZR -> "ZR"
  | Plus -> "Plus"
  | Minus -> "Minus"
  | LStick -> "LStick"
  | RStick -> "RStick"

let switch_only = function
  | Home | X | Y | ZL | ZR | Plus | Minus | LStick | RStick -> true
  | A | B | Select | Start | Right | Left | Up | Down | R | L -> false

let button_of_string s =
  List.find_opt (fun b -> string_of_button b = s) all_buttons

type stick = float * float

let in_range v = v >= -1. && v <= 1.

let stick x y =
  if in_range x && in_range y then Ok (x, y)
  else Error (Printf.sprintf "stick (%g, %g): x and y must be in -1..1" x y)

type command =
  | Press of {
      buttons : button list;
      left_stick : stick option;
      right_stick : stick option;
      hold_ms : int;
      cooldown_ms : int;
    }
  | Wait of { wait_ms : int }

let press ?left_stick ?right_stick ~hold_ms ~cooldown_ms buttons =
  Press { buttons; left_stick; right_stick; hold_ms; cooldown_ms }

let pressed_button v =
  let* s = to_string "command.press" v in
  match button_of_string s with
  | Some b -> Ok b
  | None -> error "command.press: unknown button %S" s

(* [y] before [x], as the call this replaces read its arguments. *)
let stick_of_xy what x y =
  let* y = to_float what y in
  let* x = to_float what x in
  match stick x y with Ok s -> Ok s | Error e -> error "%s: %s" what e

let stick_of_json name v =
  let what = "command." ^ name in
  let* l = to_list what v in
  match l with
  | [ x; y ] -> stick_of_xy what x y
  | _ -> error "%s: expected [x, y]" what

let stick_field name j =
  let* v = field_opt "command" name j in
  map_option (stick_of_json name) v

(* Last field first, as the record expression this replaces read them, so the
   first error is the same. *)
let press_of_json press j =
  let* cooldown_ms = int_field "command" "cooldown_ms" j in
  let* hold_ms = int_field "command" "hold_ms" j in
  let* right_stick = stick_field "right_stick" j in
  let* left_stick = stick_field "left_stick" j in
  let* buttons = to_list "command.press" press in
  let+ buttons = map_list pressed_button buttons in
  Press { buttons; left_stick; right_stick; hold_ms; cooldown_ms }

let command_of_json j =
  let* press = field_opt "command" "press" j in
  match press with
  | Some press -> press_of_json press j
  | None ->
      let+ wait_ms = int_field "command" "wait_ms" j in
      Wait { wait_ms }

let json_of_buttons buttons =
  json_of_strings (List.map string_of_button buttons)

let json_of_stick (x, y) = `List [ `Float x; `Float y ]

(* A centred stick ([None]) is left out, so a press without sticks is a v1.11
   press. *)
let json_of_press buttons ~left_stick ~right_stick ~hold_ms ~cooldown_ms =
  let stick name = Option.map (fun s -> (name, json_of_stick s)) in
  `Assoc
    (List.concat
       [
         [ ("press", json_of_buttons buttons) ];
         Option.to_list (stick "left_stick" left_stick);
         Option.to_list (stick "right_stick" right_stick);
         [ ("hold_ms", `Int hold_ms); ("cooldown_ms", `Int cooldown_ms) ];
       ])

let json_of_command = function
  | Press { buttons; left_stick; right_stick; hold_ms; cooldown_ms } ->
      json_of_press buttons ~left_stick ~right_stick ~hold_ms ~cooldown_ms
  | Wait { wait_ms } -> `Assoc [ ("wait_ms", `Int wait_ms) ]

type batch_done = { batch_id : string; seq : int; t_ms : float }

let batch_done_of_json j =
  let what = "batch_done" in
  let* t_ms = float_field what "t_ms" j in
  let* seq = int_field what "seq" j in
  let+ batch_id = string_field what "batch_id" j in
  ({ batch_id; seq; t_ms } : batch_done)

let json_of_batch_done ({ batch_id; seq; t_ms } : batch_done) =
  `Assoc
    [ ("batch_id", `String batch_id); ("seq", `Int seq); ("t_ms", `Float t_ms) ]

type submit_result = { batch_id : string; start_seq : int }

let submit_result_of_json j =
  let what = "submit.result" in
  let* start_seq = int_field what "start_seq" j in
  let+ batch_id = string_field what "batch_id" j in
  { batch_id; start_seq }

let json_of_submit_result ({ batch_id; start_seq } : submit_result) =
  `Assoc [ ("batch_id", `String batch_id); ("start_seq", `Int start_seq) ]

let cancel_result_of_json j = int_field "cancel.result" "released_seq" j
let json_of_cancel_result seq = `Assoc [ ("released_seq", `Int seq) ]

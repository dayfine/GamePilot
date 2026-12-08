module K = Code_keyboard

type game_steps = {
  read_cursor : unit -> K.key option;
  read_text_pixels : unit -> int;
  submit : Wire.command list -> unit;
  log : string -> unit;
}

(* KEYBOARD_POSITIONS_QWERTY: the first page, four rows of eleven. A letter is
   typed by its key, upper case with Shift (the left stick's click) first; the
   keyboard opens with Shift off. *)
let layout = [| "1234567890-"; "QWERTYUIOP/"; "ASDFGHJKL:'"; "ZXCVBNM,.?!" |]

let key_of_char ch =
  let ch = Char.uppercase_ascii ch in
  List.find_map
    (fun row ->
      Option.map (fun col -> { K.row; col }) (String.index_opt layout.(row) ch))
    (List.init (Array.length layout) Fun.id)

let missing text =
  String.to_seq text
  |> Seq.filter (fun ch -> key_of_char ch = None)
  |> String.of_seq

type move = { button : Wire.button; wraps : bool }

(* keyboard_get_path: the twelve columns are a ring; a move past either side
   wraps. *)
type column_ring = { columns : int; short_way : int }

let column_ring = { columns = 12; short_way = 6 }

let vertical (from : K.key) (target : K.key) =
  let n = target.row - from.row in
  List.init (abs n) (fun _ ->
      { button = (if n > 0 then Wire.Down else Wire.Up); wraps = false })

let rec horizontal col target acc =
  if col = target then List.rev acc
  else
    let right =
      if target > col then target - col <= column_ring.short_way
      else col - target > column_ring.short_way
    in
    let next = if right then col + 1 else col - 1 in
    let wraps = next < 0 || next >= column_ring.columns in
    let move = { button = (if right then Wire.Right else Wire.Left); wraps } in
    horizontal
      ((next + column_ring.columns) mod column_ring.columns)
      target (move :: acc)

let path ~(from : K.key) (target : K.key) =
  vertical from target @ horizontal from.col target.col []

(* The fork's delays, and button_hold: the Switch 1 code entry hold (two of
   its 40 ms units). *)
type press_timing = {
  hold_ms : int;
  move_release_ms : int;
  wrap_release_ms : int;
  settle_ms : int;
  shift_release_ms : int;
  key_release_ms : int;
}

let timing =
  {
    hold_ms = 80;
    move_release_ms = 200;
    wrap_release_ms = 400;
    settle_ms = 300;
    shift_release_ms = 250;
    key_release_ms = 300;
  }

type typing_limits = {
  max_move_tries : int;
  max_field_reads : int;
  min_character_pixels : int;
}

let limits =
  { max_move_tries = 10; max_field_reads = 3; min_character_pixels = 10 }

let press button release =
  Wire.press ~hold_ms:timing.hold_ms ~cooldown_ms:release [ button ]

let settle steps = steps.submit [ Wire.Wait { wait_ms = timing.settle_ms } ]

let move_letter { button; wraps } =
  let letter =
    match button with
    | Wire.Up -> "U"
    | Wire.Right -> "R"
    | Wire.Down -> "D"
    | Wire.Left -> "L"
    | b -> Wire.string_of_button b
  in
  if wraps then letter ^ "*" else letter

let moves_text moves = String.concat "" (List.map move_letter moves)

let move_command m =
  press m.button
    (if m.wraps then timing.wrap_release_ms else timing.move_release_ms)

let cursor_failure (last : K.key option) (target : K.key) ch =
  let where =
    match last with
    | Some k ->
        Printf.sprintf "the cursor is at (%d, %d), not on '%c' at (%d, %d)"
          k.row k.col ch target.row target.col
    | None ->
        Printf.sprintf
          "the cursor could not be read while moving to '%c' at (%d, %d)" ch
          target.row target.col
  in
  Printf.sprintf "System keyboard: %s, after %d tries." where
    limits.max_move_tries

let step_toward steps (cursor : K.key) (target : K.key) ch attempt =
  let moves = path ~from:cursor target in
  steps.log
    (Printf.sprintf
       "System keyboard: cursor (%d, %d) -> '%c' (%d, %d): %s, try %d."
       cursor.row cursor.col ch target.row target.col (moves_text moves)
       (attempt + 1));
  steps.submit (List.map move_command moves);
  settle steps

let no_cursor steps attempt =
  steps.log
    (Printf.sprintf "System keyboard: no cursor seen, try %d." (attempt + 1));
  settle steps

(* Read, then the path, settle, read again; up to [max_move_tries]. The cursor
   reads only on the character rows and columns: on the right column
   (backspace, Return, OK) or the bottom row it reads as none, where the fork
   steps back onto the characters. Nothing types to there. *)
let rec move_cursor steps (target : K.key) ch ~last attempt =
  if attempt >= limits.max_move_tries then Error (cursor_failure last target ch)
  else
    match steps.read_cursor () with
    | None ->
        no_cursor steps attempt;
        move_cursor steps target ch ~last (attempt + 1)
    | Some k when k = target -> Ok ()
    | Some k ->
        step_toward steps k target ch attempt;
        move_cursor steps target ch ~last:(Some k) (attempt + 1)

(* The field gained [min_character_pixels] white pixels, read up to
   [max_field_reads] times. *)
let rec field_grew steps ~before read =
  let after = steps.read_text_pixels () in
  if after >= before + limits.min_character_pixels then Ok ()
  else if read + 1 >= limits.max_field_reads then Error after
  else (
    settle steps;
    field_grew steps ~before (read + 1))

let is_upper ch = ch >= 'A' && ch <= 'Z'

let press_key steps ch =
  let before = steps.read_text_pixels () in
  let shift =
    if is_upper ch then [ press Wire.LStick timing.shift_release_ms ] else []
  in
  steps.submit (shift @ [ press Wire.A timing.key_release_ms ]);
  Result.map_error
    (fun after ->
      Printf.sprintf
        "System keyboard: pressed '%c', but the text field did not change (%d \
         -> %d white pixels)."
        ch before after)
    (field_grew steps ~before 0)

let type_char steps ch =
  match key_of_char ch with
  | None -> Error (Printf.sprintf "System keyboard: no key types '%c'." ch)
  | Some target ->
      Result.bind (move_cursor steps target ch ~last:None 0) (fun () ->
          press_key steps ch)

let type_each steps acc ch = Result.bind acc (fun () -> type_char steps ch)

let no_key text chars =
  Printf.sprintf
    "System keyboard: \"%s\" has characters with no key on the keyboard: \
     \"%s\"."
    text chars

let type_text steps text =
  match missing text with
  | "" -> String.fold_left (type_each steps) (Ok ()) text
  | chars -> Error (no_key text chars)

(* system_keyboard_text_pixels' field, in frame fractions. *)
let field_box : Wire.box = { x = 0.03; y = 0.17; w = 0.87; h = 0.105 }
let text_id = "keyboard_typing.text"

type white_ink = { min_channel : int; max_channel : int }
type frame_size = { width : float; height : float }

let white_ink = { min_channel = 191; max_channel = 255 }
let reference_frame = { width = 1920.; height = 1080. }

let probes =
  K.probes
  @ [
      Wire.color_count_probe ~id:text_id ~box:field_box ~delivery:Every
        ~min:
          (white_ink.min_channel, white_ink.min_channel, white_ink.min_channel)
        ~max:
          (white_ink.max_channel, white_ink.max_channel, white_ink.max_channel);
    ]

let field_pixels =
  field_box.w *. reference_frame.width *. field_box.h *. reference_frame.height

let text_pixels m =
  match Effects.probe m text_id with
  | Some (Wire.Color_count { fraction; _ }) ->
      Float.to_int (Float.round (fraction *. field_pixels))
  | _ -> 0

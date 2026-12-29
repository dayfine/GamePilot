type leg = { ms : int; stick : Wire.stick; buttons : Wire.button list }

let ( let* ) = Result.bind
let folder = "src/games/octopath0/assets/walks"

let parse_buttons text =
  let names =
    List.filter (fun s -> s <> "") (String.split_on_char ' ' (String.trim text))
  in
  List.fold_right
    (fun name rest ->
      let* rest = rest in
      let* button =
        Option.to_result
          ~none:("no button is named " ^ name)
          (Wire.button_of_string name)
      in
      Ok (button :: rest))
    names (Ok [])

let leg_of_numbers ~line ms x y buttons =
  match
    (int_of_string_opt ms, float_of_string_opt x, float_of_string_opt y)
  with
  | Some ms, Some x, Some y when ms > 0 ->
      let* stick = Wire.stick x y in
      let* buttons = parse_buttons (String.concat " " buttons) in
      Ok { ms; stick; buttons }
  | _ -> Error ("not a leg: " ^ line)

let parse_leg line =
  match String.split_on_char '\t' line with
  | ms :: x :: y :: buttons -> leg_of_numbers ~line ms x y buttons
  | _ -> Error ("not a leg: " ^ line)

let is_leg line = String.trim line <> "" && line.[0] <> '#'

let parse text =
  let lines = List.filter is_leg (String.split_on_char '\n' text) in
  if lines = [] then Error "the walk has no legs"
  else
    List.fold_right
      (fun line rest ->
        let* rest = rest in
        let* leg = parse_leg line in
        Ok (leg :: rest))
      lines (Ok [])

let load name =
  let* text = Repo_io.Repo_files.read_bytes (Filename.concat folder name) in
  Result.map_error (fun e -> name ^ ": " ^ e) (parse text)

let commands =
  List.map (fun leg ->
      Wire.press ~left_stick:leg.stick ~hold_ms:leg.ms ~cooldown_ms:0
        leg.buttons)

let duration_ms = List.fold_left (fun sum leg -> sum + leg.ms) 0

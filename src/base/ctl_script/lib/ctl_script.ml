type step =
  | Press of {
      buttons : Wire.button list;
      hold_ms : int;
      wait_ms : int;
      times : int;
    }
  | Stick of {
      side : [ `Left | `Right ];
      stick : Wire.stick;
      hold_ms : int;
      wait_ms : int;
    }
  | Wait of int
  | Shot of string
  | Read of string
  | Status

let default_hold_ms = 100
let default_wait_ms = 500
let named upper b = String.uppercase_ascii (Wire.string_of_button b) = upper

let button_of_name name =
  List.find_opt (named (String.uppercase_ascii name)) Wire.all_buttons

let ms what word =
  match int_of_string_opt word with
  | Some n when n >= 0 -> Ok n
  | _ -> Error (Printf.sprintf "%s: %S is not a number of ms" what word)

let ( let* ) = Result.bind

(* Splits [--hold MS] and [--wait MS] off the words. *)
let rec flags hold wait rest = function
  | [] -> Ok (hold, wait, List.rev rest)
  | "--hold" :: v :: words ->
      let* h = ms "--hold" v in
      flags (Some h) wait rest words
  | "--wait" :: v :: words ->
      let* w = ms "--wait" v in
      flags hold (Some w) rest words
  | (("--hold" | "--wait") as f) :: [] -> Error (f ^ " needs a value")
  | w :: words -> flags hold wait (w :: rest) words

let kind_name = function `Press -> "press" | `Dpad -> "dpad"

let button kind name =
  match (button_of_name name, kind) with
  | None, _ -> Error (Printf.sprintf "unknown button %S" name)
  | Some ((Wire.Up | Down | Left | Right) as b), `Dpad | Some b, `Press -> Ok b
  | Some _, `Dpad -> Error (Printf.sprintf "%S is not a direction" name)

(* A press's buttons: one name, or a chord of names joined by [+] ([A+RIGHT])
   held together; [dpad] takes one direction. *)
let add_button name acc =
  let* b = button `Press name in
  let* bs = acc in
  Ok (b :: bs)

let buttons kind word =
  match (kind, String.split_on_char '+' word) with
  | `Dpad, _ | `Press, [ _ ] -> Result.map (fun b -> [ b ]) (button kind word)
  | `Press, names -> List.fold_right add_button names (Ok [])

let press ~times buttons hold wait =
  Press
    {
      buttons;
      hold_ms = Option.value hold ~default:default_hold_ms;
      wait_ms = Option.value wait ~default:default_wait_ms;
      times;
    }

let parse_press kind name words =
  let* b = buttons kind name in
  let* hold, wait, numbers = flags None None [] words in
  let numbers = List.map (ms (kind_name kind)) numbers in
  match (kind, numbers) with
  | _, [] -> Ok (press ~times:1 b hold wait)
  | `Press, [ h ] ->
      let* h = h in
      Ok (press ~times:1 b (Some h) wait)
  | `Dpad, [ n ] ->
      let* n = n in
      if n < 1 then Error "dpad: N must be at least 1"
      else Ok (press ~times:n b hold wait)
  | _, [ h; w ] ->
      let* h = h in
      let* w = w in
      Ok (press ~times:1 b (Some h) (Some w))
  | _ -> Error (kind_name kind ^ ": too many numbers")

let float_word word =
  match float_of_string_opt word with
  | Some v -> Ok v
  | None -> Error (Printf.sprintf "stick: %S is not a number" word)

let parse_stick side x y words =
  let* x = float_word x in
  let* y = float_word y in
  let* stick = Wire.stick x y in
  let* hold, wait, numbers = flags None None [] words in
  let* hold, wait =
    match List.map (ms "stick") numbers with
    | [] -> Ok (hold, wait)
    | [ h ] -> Result.map (fun h -> (Some h, wait)) h
    | [ h; w ] ->
        let* h = h in
        let* w = w in
        Ok (Some h, Some w)
    | _ -> Error "stick: too many numbers"
  in
  Ok
    (Stick
       {
         side;
         stick;
         hold_ms = Option.value hold ~default:default_hold_ms;
         wait_ms = Option.value wait ~default:default_wait_ms;
       })

let shot_path file =
  if Filename.extension file = "" then file ^ ".png" else file

let parse_words = function
  | "stick" :: x :: y :: words -> parse_stick `Left x y words
  | "rstick" :: x :: y :: words -> parse_stick `Right x y words
  | "press" :: name :: words -> parse_press `Press name words
  | "dpad" :: name :: words -> parse_press `Dpad name words
  | [ "wait"; v ] -> Result.map (fun n -> Wait n) (ms "wait" v)
  | [ "shot"; file ] -> Ok (Shot (shot_path file))
  | [ "read"; reader ] -> Ok (Read reader)
  | [ "status" ] -> Ok Status
  | [] -> Error "no command"
  | words ->
      Error (Printf.sprintf "unknown command %S" (String.concat " " words))

let parse_line line =
  let text =
    match String.index_opt line '#' with
    | Some i -> String.sub line 0 i
    | None -> line
  in
  match
    String.split_on_char ' ' (String.trim text) |> List.filter (( <> ) "")
  with
  | [] -> Ok None
  | words -> Result.map Option.some (parse_words words)

let sends_input = function
  | Press _ | Stick _ | Wait _ -> true
  | Shot _ | Read _ | Status -> false

let commands = function
  | Press { buttons; hold_ms; wait_ms; times } ->
      List.init times (fun _ ->
          Wire.press ~hold_ms ~cooldown_ms:wait_ms buttons)
  | Stick { side = `Left; stick; hold_ms; wait_ms } ->
      [ Wire.press ~left_stick:stick ~hold_ms ~cooldown_ms:wait_ms [] ]
  | Stick { side = `Right; stick; hold_ms; wait_ms } ->
      [ Wire.press ~right_stick:stick ~hold_ms ~cooldown_ms:wait_ms [] ]
  | Wait wait_ms -> [ Wire.Wait { wait_ms } ]
  | Shot _ | Read _ | Status -> []

type reader = {
  name : string;
  doc : string;
  read : picture:Wire.box -> (string * string) list;
}

let game_readers ~game readers =
  List.map (fun r -> { r with name = game ^ "_" ^ r.name }) readers

(* The readers whose name is [name] after a game's prefix. *)
let prefixed_as name readers =
  let suffix = "_" ^ name in
  List.filter (fun r -> String.ends_with ~suffix r.name) readers

(* Why [name] names no reader, with the game-named readers it could mean. *)
let unknown_reader name readers =
  let named = List.map (fun r -> r.name) (prefixed_as name readers) in
  let hint =
    if named = [] then ""
    else "; each reader names its game: " ^ String.concat ", " named
  in
  "unknown reader " ^ name ^ hint

let find_reader readers name =
  match List.find_opt (fun r -> r.name = name) readers with
  | Some r -> Ok r
  | None -> Error (unknown_reader name readers)

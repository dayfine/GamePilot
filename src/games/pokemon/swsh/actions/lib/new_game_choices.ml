let tags =
  [ "en"; "es"; "fr"; "de"; "it"; "ja-hira"; "ja"; "ko"; "zh-hans"; "zh-hant" ]

let language_index = function
  | "en" -> Some 0
  | "es" -> Some 1
  | "fr" -> Some 2
  | "de" -> Some 3
  | "it" -> Some 4
  | "ja-hira" -> Some 5
  | "ja" -> Some 6
  | "ko" -> Some 7
  | "zh-hans" -> Some 8
  | "zh-hant" -> Some 9
  | _ -> None

type t = { language : string; look : int; name : string }

let default = { language = "en"; look = 1; name = "Shield" }
let name_limit = 12
let looks = 8

let language_problem tag =
  if Option.is_some (language_index tag) then None
  else
    Some
      (Printf.sprintf "unsupported language tag: %s (%s)" tag
         (String.concat ", " tags))

(* Checked for keys first: every character with a key is one byte. *)
let name_problem name =
  let missing = Switch.Keyboard_typing.missing name in
  if name = "" then Some "the name is empty"
  else if missing <> "" then
    Some
      (Printf.sprintf "the keyboard's first page has no key for \"%s\"" missing)
  else if String.length name > name_limit then
    Some
      (Printf.sprintf "the name \"%s\" has %d characters, over %d" name
         (String.length name) name_limit)
  else None

let problem c =
  match language_problem c.language with
  | Some p -> Some p
  | None ->
      if c.look < 1 || c.look > looks then
        Some (Printf.sprintf "look %d is not 1 to %d" c.look looks)
      else name_problem c.name

module Args = Pokemon_new_game.New_game_args

let decls =
  Args.decls ~tags ~looks
    {
      language_doc =
        "the game's language, by tag, picked on 00.00-new-game's language grid";
      look_doc =
        "the look: 1 to 4 along the picker's top row, 5 to 8 the bottom";
      name_doc = "the player's name, typed on the Switch keyboard";
    }

let over (given : string Args.t) c =
  {
    language = Option.value given.language ~default:c.language;
    look = Option.value given.look ~default:c.look;
    name = Option.value given.name ~default:c.name;
  }

let over_options options c =
  Result.map
    (fun given -> over given c)
    (Args.of_run_options ~of_tag:Option.some options)

(* Any tag is read; {!problem} checks it against the list. *)
let of_args args =
  Result.map
    (fun given -> over given default)
    (Args.of_args ~language:Result.ok args)

let describe c = Printf.sprintf "%s, look %d, \"%s\"" c.language c.look c.name

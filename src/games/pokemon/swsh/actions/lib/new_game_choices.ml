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

module Shared = Pokemon_new_game.New_game_choices

type t = { language : string; look : int; name : string }

let to_shared (c : t) : string Shared.t =
  { language = c.language; look = c.look; name = c.name }

let of_shared (c : string Shared.t) : t =
  { language = c.language; look = c.look; name = c.name }

let default = { language = "en"; look = 1; name = "Shield" }
let name_limit = 12
let looks = 8

let language_problem tag =
  if Option.is_some (language_index tag) then None
  else
    Some
      (Printf.sprintf "unsupported language tag: %s (%s)" tag
         (String.concat ", " tags))

let problem c =
  match language_problem c.language with
  | Some p -> Some p
  | None -> (
      match Shared.look_problem ~looks c.look with
      | Some p -> Some p
      | None -> Shared.name_problem ~limit:name_limit c.name)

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

let over_options options c =
  Result.map of_shared
    (Shared.over_options ~of_tag:Option.some options (to_shared c))

(* Any tag is read; {!problem} checks it against the list. *)
let of_args args =
  Result.map of_shared
    (Shared.of_args ~language:Result.ok ~default:(to_shared default) args)

let describe c = Shared.describe ~tag:Fun.id (to_shared c)

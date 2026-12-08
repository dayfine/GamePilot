let tags = [ "en"; "es-ES"; "fr"; "de"; "it"; "ja"; "ko"; "zh-Hans"; "zh-Hant" ]
let latin_page = [ "en"; "es-ES"; "fr"; "de"; "it"; "ja"; "zh-Hans"; "zh-Hant" ]
let typed tag = List.mem tag latin_page

module Shared = Pokemon_new_game.New_game_choices

type t = { language : string; look : int; name : string }

let to_shared (c : t) : string Shared.t =
  { language = c.language; look = c.look; name = c.name }

let of_shared (c : string Shared.t) : t =
  { language = c.language; look = c.look; name = c.name }

let default = { language = "en"; look = 1; name = "Kosmos" }
let name_limit = 12
let looks = 8

let language_problem tag =
  if not (List.mem tag tags) then
    Some
      (Printf.sprintf "language %s is not on the list (%s)" tag
         (String.concat ", " tags))
  else if not (typed tag) then
    Some
      (Printf.sprintf
         "language %s: its name keyboard does not open on the Latin page \
          00.00-new-game types on (%s only)"
         tag
         (String.concat ", " latin_page))
  else None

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
        "the game's language, by tag: picked on the new game's list, and the \
         text every later checkpoint reads (en or zh-Hant)";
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

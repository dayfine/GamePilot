type 'language t = {
  language : 'language option;
  look : int option;
  name : string option;
}

let none = { language = None; look = None; name = None }
let given t = t <> none

type docs = { language_doc : string; look_doc : string; name_doc : string }

let decls ~tags ~looks docs : Run_options.declared list =
  [
    {
      key = "language";
      value = One_of tags;
      presence = Optional;
      doc = docs.language_doc;
    };
    {
      key = "look";
      value = Int_range (1, looks);
      presence = Optional;
      doc = docs.look_doc;
    };
    { key = "name"; value = Text; presence = Optional; doc = docs.name_doc };
  ]

let ( let* ) = Result.bind

let language_option ~of_tag options =
  match Option.map of_tag (Run_options.find options "language") with
  | None -> Ok None
  | Some (Some l) -> Ok (Some l)
  | Some None -> Error "--options language: not a language tag"

let of_run_options ~of_tag options =
  let* language = language_option ~of_tag options in
  Ok
    {
      language;
      look = Run_options.int options "look";
      name = Run_options.find options "name";
    }

let arg ~language t = function
  | "language", `String tag ->
      Result.map (fun l -> { t with language = Some l }) (language tag)
  | "look", `Int look -> Ok { t with look = Some look }
  | "name", `String name -> Ok { t with name = Some name }
  | key, _ ->
      Error
        (key
       ^ ": the args are language (a tag), look (a whole number) and name (a \
          string)")

let of_args ~language args =
  List.fold_left
    (fun acc a -> Result.bind acc (fun t -> arg ~language t a))
    (Ok none) args

let refused_options =
  "--options language, look and name are 00.00-new-game's choices, and this \
   series has no new game: start it at 00.00-new-game, or drop them"

type t = Scarlet | Violet

let default = Scarlet
let key = "game"
let words = [ ("scarlet", Scarlet); ("violet", Violet) ]

let decl : Run_options.declared =
  {
    key;
    value = One_of (List.map fst words);
    presence = Optional;
    doc =
      "the game played (scarlet when not given): 00.00-new-game launches it, \
       and any other checkpoint's first attempt checks it runs";
  }

let of_options options =
  match Run_options.find options key with
  | None -> Ok default
  | Some w -> (
      match List.assoc_opt w words with
      | Some g -> Ok g
      | None -> Error ("--options game: not a game: " ^ w))

let name = function Scarlet -> "Scarlet" | Violet -> "Violet"

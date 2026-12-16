type t = Sprigatito | Fuecoco | Quaxly

let default = Fuecoco
let key = "starter"

let words =
  [ ("sprigatito", Sprigatito); ("fuecoco", Fuecoco); ("quaxly", Quaxly) ]

let decl : Run_options.declared =
  {
    key;
    value = One_of (List.map fst words);
    presence = Optional;
    doc =
      "the starter used by 01.03-pick-starter and 19.04-league-reception \
       (fuecoco when not given, the fork's default)";
  }

let given options = Option.is_some (Run_options.find options key)

let of_options options =
  match Run_options.find options key with
  | None -> Ok default
  | Some w -> (
      match List.assoc_opt w words with
      | Some s -> Ok s
      | None -> Error ("--options starter: not a starter: " ^ w))

let name = function
  | Sprigatito -> "Sprigatito"
  | Fuecoco -> "Fuecoco"
  | Quaxly -> "Quaxly"

type t = Fight | Flee

let default = Fight
let key = "wild"
let words = [ ("fight", Fight); ("flee", Flee) ]

let decl : Run_options.declared =
  {
    key;
    value = One_of (List.map fst words);
    presence = Optional;
    doc =
      "what walks do with a wild battle (fight when not given): fight it, \
       fleeing after 3 turns not won, or flee at once";
  }

let of_options options =
  match Run_options.find options key with
  | None -> Ok default
  | Some w -> (
      match List.assoc_opt w words with
      | Some c -> Ok c
      | None -> Error ("--options wild: not fight or flee: " ^ w))

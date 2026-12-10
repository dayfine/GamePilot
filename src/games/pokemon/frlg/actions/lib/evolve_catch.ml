type by = Level of int | Stone of string
type step = { into : string; by : by }

let ( let* ) = Result.bind
let key = "evolve"

let declared : Run_options.declared =
  {
    key;
    value = Text;
    presence = Optional;
    doc =
      "evolve each catch before its deposit, <into>:<level or stone>,... (e.g. \
       metapod:7,butterfree:10); set per copy from the census";
  }

let by_text = function Level n -> string_of_int n | Stone s -> s

let to_text steps =
  String.concat "," (List.map (fun s -> s.into ^ ":" ^ by_text s.by) steps)

let by_of_text how =
  match int_of_string_opt how with
  | Some n -> Ok (Level n)
  | None when List.mem how Evolution_stone.stones -> Ok (Stone how)
  | None -> Error (how ^ " is neither a level nor an evolution stone")

let step_of_text text =
  match String.split_on_char ':' text with
  | [ into; how ] when into <> "" ->
      Result.map (fun by -> { into; by }) (by_of_text how)
  | _ -> Error (text ^ " is not <into>:<level or stone>")

let of_options options =
  match Run_options.find options key with
  | None -> Ok []
  | Some text ->
      let add acc t =
        let* steps = acc in
        Result.map (fun s -> steps @ [ s ]) (step_of_text t)
      in
      Result.map_error
        (fun e -> "--options evolve: " ^ e)
        (List.fold_left add (Ok []) (String.split_on_char ',' text))

let stored_as options species =
  match of_options options with
  | Ok steps -> (
      match List.rev steps with last :: _ -> last.into | [] -> species)
  | Error _ -> species

let item = function Level _ -> "rare-candy" | Stone s -> s

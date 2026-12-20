type by = Level of int | Stone of string | Trade of string option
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

let stage_key = "stage"

let stage_declared : Run_options.declared =
  {
    key = stage_key;
    value = Text;
    presence = Optional;
    doc =
      "the living-dex stage a catch fills (e.g. alakazam): its deposit goes to \
       that slot, a stage before a trade waiting there; set per copy from the \
       census";
  }

let stage options = Run_options.find options stage_key
let trade_items = [ "kings-rock"; "metal-coat"; "dragon-scale"; "up-grade" ]

let rec by_hand = function
  | { by = Trade _; _ } :: _ | [] -> []
  | s :: rest -> s :: by_hand rest

let step_text s =
  match s.by with
  | Level n -> Some (s.into ^ ":" ^ string_of_int n)
  | Stone stone -> Some (s.into ^ ":" ^ stone)
  | Trade _ -> None

let to_text steps =
  String.concat "," (List.filter_map step_text (by_hand steps))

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

let item = function
  | Level _ -> Some "rare-candy"
  | Stone s -> Some s
  | Trade _ -> None

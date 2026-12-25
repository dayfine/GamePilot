type t = string option ref

let create () = ref None
let hold t name = t := Some name
let saved t = t := None
let held t = !t
let unnamed = "the catch"

let caught (end_ : Wild_rng.end_) (capture : Capture.result option) =
  match (end_, capture) with
  | (Shiny | Star_in_doubt), Some { caught; _ } -> (
      match List.rev caught with
      | { species = Some species; _ } :: _ -> Some species
      | _ -> Some unnamed)
  | (Shiny | Star_in_doubt), None -> Some unnamed
  | _ -> None

let hold_caught t end_ capture = Option.iter (hold t) (caught end_ capture)

let reason t failure =
  Option.map
    (fun name ->
      Printf.sprintf "%s is a shiny not saved yet, and the run failed (%s)" name
        failure)
    !t

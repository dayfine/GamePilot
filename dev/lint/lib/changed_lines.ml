type t = All | Lines of (string, int list) Hashtbl.t

let all = All
let is_all = function All -> true | Lines _ -> false
let expected_files = 64

let add table line =
  match String.split_on_char ' ' (String.trim line) with
  | [ "" ] -> Ok ()
  | [ path; n ] when Option.is_some (int_of_string_opt n) ->
      let known = Option.value ~default:[] (Hashtbl.find_opt table path) in
      Ok (Hashtbl.replace table path (int_of_string n :: known))
  | _ -> Error (Printf.sprintf "expected 'PATH LINE', got '%s'" line)

let parse text =
  let table = Hashtbl.create expected_files in
  let step result line = Result.bind result (fun () -> add table line) in
  String.split_on_char '\n' text
  |> List.fold_left step (Ok ())
  |> Result.map (fun () -> Lines table)

let touches t ~path ~first ~last =
  match t with
  | All -> true
  | Lines table ->
      Hashtbl.find_opt table path
      |> Option.value ~default:[]
      |> List.exists (fun n -> n >= first && n <= last)

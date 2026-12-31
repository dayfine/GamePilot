type t = (string * string) list

let entry line =
  match String.index_opt line ' ' with
  | Some i ->
      Some
        ( String.sub line 0 i,
          String.sub line (i + 1) (String.length line - i - 1) )
  | None -> None

let of_string text = List.filter_map entry (Data_files.data_lines text)
let load = Data_files.load (fun text -> Ok (of_string text))

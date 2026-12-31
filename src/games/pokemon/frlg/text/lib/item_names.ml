type pocket = Items | Key_items | Poke_balls | Tm_case | Berry_pouch
type t = (pocket * string) list

let pocket_of_string = function
  | "items" -> Ok Items
  | "key_items" -> Ok Key_items
  | "poke_balls" -> Ok Poke_balls
  | "tm_case" -> Ok Tm_case
  | "berry_pouch" -> Ok Berry_pouch
  | s -> Error ("item pocket " ^ s)

let split_entry line =
  match String.index_opt line ' ' with
  | Some i ->
      Result.map
        (fun p -> (p, String.sub line (i + 1) (String.length line - i - 1)))
        (pocket_of_string (String.sub line 0 i))
  | None -> Error ("item line " ^ line)

let of_string text = Data_files.map_ok split_entry (Data_files.data_lines text)
let load = Data_files.load of_string

let in_pocket t pocket =
  List.filter_map (fun (p, name) -> if p = pocket then Some name else None) t

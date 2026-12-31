type t = (string * string) list

(* The same [<item> <move>] lines as the species names file. *)
let of_string = Species_names.of_string
let load = Species_names.load
let names t = List.map snd t

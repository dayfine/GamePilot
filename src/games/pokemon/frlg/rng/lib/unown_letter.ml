type t = int

let letters = 26
let marks = [ "!"; "?" ]
let all = List.init (letters + List.length marks) Fun.id

let to_string t =
  if t < letters then String.make 1 (Char.chr (Char.code 'a' + t))
  else List.nth marks (t - letters)

let of_string s = List.find_opt (fun t -> to_string t = s) all
let to_text t = String.uppercase_ascii (to_string t)
let of_pid = Pokemon_generation.unown_form_of_pid
let prefix = "unown-"
let species t = prefix ^ to_string t
let of_species s = List.find_opt (fun t -> species t = s) all

let of_slots slots =
  Array.to_list slots
  |> List.filter_map Wild_encounter.unown_form_of_slot
  |> List.sort_uniq Int.compare

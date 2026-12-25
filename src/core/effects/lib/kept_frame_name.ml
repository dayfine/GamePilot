let prefix = "kept-"

(* Lower-case letters and digits; anything else a dash. *)
let clean stem =
  String.map
    (fun c ->
      match Char.lowercase_ascii c with
      | ('a' .. 'z' | '0' .. '9') as c -> c
      | _ -> '-')
    stem

type folder = { dir : string; mutable kept : (string * int) list }

let folder dir = { dir; kept = [] }
let path folder name = Filename.concat folder.dir name

let next_path folder stem =
  let stem = clean stem in
  let n = 1 + Option.value ~default:0 (List.assoc_opt stem folder.kept) in
  folder.kept <- (stem, n) :: List.remove_assoc stem folder.kept;
  path folder (Printf.sprintf "%s%s-%d.png" prefix stem n)

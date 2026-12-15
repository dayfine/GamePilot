module J = Json_field

type t = (string * string) list

let ( let* ) = Result.bind
let asset = "src/games/pokemon/frlg/assets/shiny_living_dex.json"
let slug s = String.lowercase_ascii (String.trim s)

let step ~where fields =
  let* from = J.string ~where "from" fields in
  let* into = J.string ~where "into" fields in
  Ok (slug from, slug into)

let entry ~where fields = J.records ~where "evolve" fields step

let decode ~where json =
  let* fields = J.as_object where json in
  let* steps = J.records ~where "needs" fields entry in
  Ok (List.concat steps)

let load () =
  let* json = Repo_io.Repo_files.read_json asset in
  decode ~where:(Filename.basename asset ^ ": ") json

(* Breadth first from the species: each stage one more evolution away comes
   after the nearer ones. *)
let later_stages evolutions species =
  let into s =
    List.filter_map (fun (f, i) -> if f = s then Some i else None) evolutions
  in
  let rec go found = function
    | [] -> found
    | s :: queue ->
        let fresh =
          List.filter (fun i -> i <> species && not (List.mem i found)) (into s)
        in
        go (found @ fresh) (queue @ fresh)
  in
  go [] [ species ]

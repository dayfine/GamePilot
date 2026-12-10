type template = { name : string; png : string }
type t = template list

let make ~logged allowed =
  match List.find_opt (fun t -> List.mem t.png logged) allowed with
  | Some t ->
      Error
        (Printf.sprintf
           "template %s is uploaded in the log already: allow only new ones"
           t.name)
  | None -> Ok allowed

let take allowed png =
  match List.partition (fun t -> t.png = png) allowed with
  | t :: _, rest -> Some (t, rest)
  | [], _ -> None

let hash t = Digest.to_hex (Digest.string t.png)
let unused = List.map (fun t -> t.name)

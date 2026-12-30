open Json_fields

type t = { x : float; y : float; w : float; h : float }

(* Each decoder reads the last field first, as the record expression it
   replaces did, so the first error is the same. *)
let of_json j =
  let f = float_field "box" in
  let* h = f "h" j in
  let* w = f "w" j in
  let* y = f "y" j in
  let+ x = f "x" j in
  { x; y; w; h }

let to_json { x; y; w; h } =
  `Assoc [ ("x", `Float x); ("y", `Float y); ("w", `Float w); ("h", `Float h) ]

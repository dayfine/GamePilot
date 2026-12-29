open Sv_readers

type t = Landmark_sight.t option

let read_by = "lone_tree"
let none = None
let begins t = t
let probes _ ~picture = Lone_tree.probes ~picture

let look t ~camera (m : Effects.measurements) =
  match Lone_tree.read m with
  | Some crown -> Some (Landmark_sight.of_box ~camera ~at_ms:m.t_ms crown)
  | None -> t

let last t = t

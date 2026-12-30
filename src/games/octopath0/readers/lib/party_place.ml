type side = Front | Back
type t = { row : int; side : side }

let rows = 4

let all =
  List.concat_map
    (fun row -> [ { row; side = Front }; { row; side = Back } ])
    (List.init rows Fun.id)

let text { row; side } =
  Printf.sprintf "row %d %s" (row + 1)
    (match side with Front -> "front" | Back -> "back")

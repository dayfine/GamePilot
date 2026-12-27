module Overworld_camera = Sv_avoid.Overworld_camera

type what = Open | Drop | Wall
type sector = { what : what; ahead : float }
type t = { left : sector; centre : sector; right : sector }

let nothing = { what = Open; ahead = 0. }
let open_ground = { left = nothing; centre = nothing; right = nothing }
let bearing_deg = 20.
let half_width_deg = 10.
let reach = 3.

let sector_of deg =
  if Float.abs deg <= half_width_deg then Some `Centre
  else if Float.abs (deg +. bearing_deg) <= half_width_deg then Some `Left
  else if Float.abs (deg -. bearing_deg) <= half_width_deg then Some `Right
  else None

(* A sector's end of ground is laid out as points across its span, this far
   apart along the arc at its distance, so that the walk's ground memory
   (cells of a quarter second) holds a line, not a dot. *)
let spacing = 0.25

let point ~ahead deg : Overworld_camera.pokemon =
  let a = Overworld_camera.radians deg in
  { ahead = ahead *. cos a; side = ahead *. sin a }

let points ~middle_deg (s : sector) =
  if s.what = Open || s.ahead > reach then []
  else
    let span = Overworld_camera.radians (2. *. half_width_deg) *. s.ahead in
    let n = max 1 (int_of_float (Float.ceil (span /. spacing))) in
    let step = 2. *. half_width_deg /. float_of_int n in
    List.init (n + 1) (fun i ->
        point ~ahead:s.ahead
          (middle_deg -. half_width_deg +. (step *. float_of_int i)))

let rocks t =
  points ~middle_deg:(-.bearing_deg) t.left
  @ points ~middle_deg:0. t.centre
  @ points ~middle_deg:bearing_deg t.right

let sector_text name (s : sector) =
  match s.what with
  | Open -> name ^ " open"
  | Drop -> Printf.sprintf "%s drop %.1f" name s.ahead
  | Wall -> Printf.sprintf "%s wall %.1f" name s.ahead

let text t =
  String.concat " "
    [
      sector_text "L" t.left; sector_text "C" t.centre; sector_text "R" t.right;
    ]

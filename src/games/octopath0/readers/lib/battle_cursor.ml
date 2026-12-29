type t = Commands of int | Skills of int

type command =
  | Attack
  | Own_skills
  | Learned_skills
  | Supporters
  | Items
  | Defend
  | Escape

let commands =
  [ Attack; Own_skills; Learned_skills; Supporters; Items; Defend; Escape ]

let row_of_command c =
  Option.value ~default:0 (List.find_index (fun d -> d = c) commands)

let id = "octopath0.battle_cursor"
let box : Switch.Native_box.t = { x = 1085; y = 637; w = 115; h = 303 }

let size : White_hand.size =
  {
    narrowest = 18.;
    widest = 32.;
    shortest = 13.;
    tallest = 24.;
    least_area = 180.;
  }

let whiter_than = 200
let probes ~picture = White_hand.probe ~picture ~id ~whiter_than size box

type rows = { first : float; pitch : float; sway : float; reach : float }

(* The camera sways the list right and up together, so a hand's height is its
   top plus a tenth of its left edge. Here: that height for the first command,
   the rows' pitch, and how far off a row a hand may be (45 captures were all
   within 2 px of a row). *)
let command_rows = { first = 763.05; pitch = 39.; sway = 0.1; reach = 3. }
let first_skill = 810.75

let row_at ~first height =
  let r = Float.round ((height -. first) /. command_rows.pitch) in
  let off = Float.abs (height -. first -. (r *. command_rows.pitch)) in
  if off <= command_rows.reach && r >= 0. then Some (int_of_float r) else None

let list_at (x, y) =
  let height = y +. (command_rows.sway *. x) in
  match row_at ~first:command_rows.first height with
  | Some r when r < List.length commands -> Some (Commands r)
  | _ -> Option.map (fun r -> Skills r) (row_at ~first:first_skill height)

let read m =
  match List.filter_map list_at (White_hand.read m id) with
  | [ cursor ] -> Some cursor
  | _ -> None

let text = function
  | Commands r -> Printf.sprintf "command row %d" r
  | Skills r -> Printf.sprintf "skill row %d" r

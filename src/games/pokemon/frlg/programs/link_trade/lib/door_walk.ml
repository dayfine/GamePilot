open Grid_geometry

let ( let* ) = Result.bind

type game_steps = {
  read_upstairs : unit -> int option;
  read_downstairs : unit -> int option;
  tap : Direction.t -> unit;
  turn : Direction.t -> unit;
  west_to_stairs : int -> bool;
  walk_out : unit -> (unit, string) result;
  log : string -> unit;
}

let rows_to_stairs = 2
let stairs_x = 1

(* The first tap west only turns the player; the rest stand in for dropped
   ones. *)
let spare_west_taps = 3
let last_read_x = 6
let max_column_taps = 8
let walk_tries = 3

(* From the stairs' end of 2F to its east wall, and from the stairs' row up
   into the counter, with a tap to spare for a dropped one. *)
let taps_to_east_wall = 15
let taps_to_counter = 4

let repeat n f =
  for _ = 1 to n do
    f ()
  done

let rec to_last_read steps taps_left =
  match steps.read_downstairs () with
  | Some x when x = last_read_x -> Ok ()
  | Some x when taps_left > 0 ->
      steps.log
        (Printf.sprintf "[Door] 1F column %d, tapping toward %d" x last_read_x);
      steps.tap (if x < last_read_x then East else West);
      to_last_read steps (taps_left - 1)
  | Some x -> Error (Printf.sprintf "door walk: 1F at x = %d" x)
  | None -> Error "door walk: lost the 1F column"

(* A dropped tap south leaves the player a row above the stairs, where no
   tap west reaches them: back to the east wall and the counter, which stop
   the player on row 4 again. *)
let back_to_counter steps =
  steps.log "[Door] not down the stairs: again from the counter";
  repeat taps_to_east_wall (fun () -> steps.tap East);
  repeat taps_to_counter (fun () -> steps.tap North);
  steps.turn South

let rec to_first_floor steps tries =
  let* x =
    Option.to_result ~none:"door walk: the 2F column does not read"
      (steps.read_upstairs ())
  in
  steps.log (Printf.sprintf "[Door] 2F column %d" x);
  repeat rows_to_stairs (fun () -> steps.tap South);
  if steps.west_to_stairs (x - stairs_x + spare_west_taps) then Ok ()
  else if tries > 1 then (
    back_to_counter steps;
    to_first_floor steps (tries - 1))
  else Error "door walk: the stairs' fade does not show"

let walk steps =
  let* () = to_first_floor steps walk_tries in
  let* () = to_last_read steps max_column_taps in
  steps.tap East;
  steps.walk_out ()

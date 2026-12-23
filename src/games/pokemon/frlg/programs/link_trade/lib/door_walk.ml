open Grid_geometry

let ( let* ) = Result.bind

type game_steps = {
  read_upstairs : unit -> int option;
  read_downstairs : unit -> int option;
  tap : Direction.t -> unit;
  walk_out : unit -> (unit, string) result;
  log : string -> unit;
}

let rows_to_stairs = 2
let stairs_x = 1
let stairs_tries = 3
let last_read_x = 6
let max_column_taps = 8

let repeat n f =
  for _ = 1 to n do
    f ()
  done

(* West along row 6 onto the stairs, until the 1F column reads. *)
let rec down_stairs steps tries =
  match steps.read_downstairs () with
  | Some x -> Ok x
  | None when tries <= 0 -> Error "door walk: the 1F column does not read"
  | None ->
      steps.tap West;
      down_stairs steps (tries - 1)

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

let walk steps =
  let* x =
    Option.to_result ~none:"door walk: the 2F column does not read"
      (steps.read_upstairs ())
  in
  steps.log (Printf.sprintf "[Door] 2F column %d" x);
  repeat rows_to_stairs (fun () -> steps.tap South);
  repeat (x - stairs_x) (fun () -> steps.tap West);
  let* _ = down_stairs steps stairs_tries in
  let* () = to_last_read steps max_column_taps in
  steps.tap East;
  steps.walk_out ()

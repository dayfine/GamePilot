module Failure = Engine_run.Failure

type pair = { direction : Cup_spin.direction; rounds : int }

type ride = {
  pattern : pair list;
  right_lane : pair option;
  step_ms : int;
  settle_ms : int;
  timeout_ms : int;
}

type game_steps = {
  spin : Cup_spin.spin -> (unit, Failure.cause) result;
  control_free : unit -> (bool, Failure.cause) result;
  in_right_lane : unit -> bool;
  now : unit -> float;
  log : string -> unit;
}

let action_name = "ride_cup"
let timeout_code = "cup_ride_timeout"
let default_timeout_ms = 120_000
let ( let* ) = Result.bind
let where = action_name ^ " args: "

let at_least least name n =
  if n >= least then Ok n
  else Error (Printf.sprintf "%s%s must be at least %d." where name least)

let int_or ~default ~least name args =
  match Json_field.find name args with
  | None -> Ok default
  | Some _ ->
      Result.bind (Json_field.int ~where name args) (at_least least name)

let pair_error i =
  Printf.sprintf
    "%spattern[%d] must be [\"clockwise\" or \"anticlockwise\", rounds of 1 or \
     more]."
    where i

let named_pair name rounds =
  Option.map
    (fun direction -> { direction; rounds })
    (Cup_spin.direction_of_string name)

let pair_of_json i json =
  let pair =
    match json with
    | `List [ `String name; `Int rounds ] when rounds >= 1 ->
        named_pair name rounds
    | _ -> None
  in
  Option.to_result ~none:(pair_error i) pair

let pattern_of_args args =
  let* items = Json_field.list_opt ~where "pattern" args in
  match items with
  | None -> Error (where ^ "pattern is missing.")
  | Some [] -> Error (where ^ "pattern must have at least one pair.")
  | Some items -> Json_field.mapi_list pair_of_json items

let right_lane_error =
  where
  ^ "right_lane must be [\"clockwise\" or \"anticlockwise\", rounds of 1 or \
     more]."

let right_lane_of_args args =
  match Json_field.find "right_lane" args with
  | None -> Ok None
  | Some json ->
      pair_of_json 0 json |> Result.map Option.some
      |> Result.map_error (fun _ -> right_lane_error)

let of_args args =
  let* pattern = pattern_of_args args in
  let* right_lane = right_lane_of_args args in
  let* step_ms =
    int_or ~default:Cup_spin.default_step_ms ~least:1 "step_ms" args
  in
  let* settle_ms =
    int_or ~default:Cup_spin.default_settle_ms ~least:0 "settle_ms" args
  in
  let* timeout_ms =
    int_or ~default:default_timeout_ms ~least:1 "timeout_ms" args
  in
  Ok { pattern; right_lane; step_ms; settle_ms; timeout_ms }

let spin_of ride (pair : pair) : Cup_spin.spin =
  {
    direction = pair.direction;
    rounds = pair.rounds;
    step_ms = ride.step_ms;
    settle_ms = ride.settle_ms;
  }

let timed_out ride ~pairs =
  Failure.cause timeout_code
    (Printf.sprintf "SwSh cup: no free control after %d pairs in %d ms." pairs
       ride.timeout_ms)

let freed steps ~pairs =
  steps.log (Printf.sprintf "SwSh cup: control free after %d pairs." pairs);
  Ok ()

(* The right-lane pair, while the cup is in that lane; else the pattern's
   next pair, whose index moves on only when it is used. *)
let next_pair steps ride pattern next =
  match ride.right_lane with
  | Some pair when steps.in_right_lane () -> (pair, next)
  | _ -> (pattern.(next mod Array.length pattern), next + 1)

let run steps ride =
  let pattern = Array.of_list ride.pattern in
  let deadline = steps.now () +. float_of_int ride.timeout_ms in
  let rec ride_from ~pairs ~next =
    if Array.length pattern = 0 then
      Error (Failure.cause ~repeats:true "bad_args" "empty cup pattern")
    else if steps.now () >= deadline then Error (timed_out ride ~pairs)
    else
      let pair, next = next_pair steps ride pattern next in
      let* () = steps.spin (spin_of ride pair) in
      let* free = steps.control_free () in
      if free then freed steps ~pairs:(pairs + 1)
      else ride_from ~pairs:(pairs + 1) ~next
  in
  ride_from ~pairs:0 ~next:0

let action steps _ args =
  match of_args args with
  | Error msg -> Error (Failure.cause ~repeats:true "bad_args" msg)
  | Ok ride -> run steps ride

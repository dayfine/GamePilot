module Failure = Engine_run.Failure

type direction = Clockwise | Anticlockwise

type spin = {
  direction : direction;
  rounds : int;
  step_ms : int;
  settle_ms : int;
}

type game_steps = { submit : Wire.command list -> unit; log : string -> unit }

let action_name = "spin_cup"
let default_step_ms = 60
let default_settle_ms = 2500
let steps_per_round = 12
let full_turn_deg = 360.
let half_turn_deg = 180.
let step_deg = full_turn_deg /. float_of_int steps_per_round
let ( let* ) = Result.bind

let headings direction =
  List.init steps_per_round (fun i ->
      let deg = float_of_int i *. step_deg in
      match direction with
      | Clockwise -> deg
      | Anticlockwise -> if i = 0 then 0. else full_turn_deg -. deg)

(* Heading 0 is north (stick up), 90 east (stick right). *)
let stick_of_heading deg =
  let rad = deg *. Float.pi /. half_turn_deg in
  Wire.stick (Float.sin rad) (Float.cos rad)

let press step_ms deg =
  match stick_of_heading deg with
  | Error detail -> Error (Failure.cause action_name detail)
  | Ok left_stick ->
      Ok (Wire.press ~left_stick ~hold_ms:step_ms ~cooldown_ms:0 [])

let round spin =
  List.fold_right
    (fun deg acc ->
      let* rest = acc in
      let* cmd = press spin.step_ms deg in
      Ok (cmd :: rest))
    (headings spin.direction) (Ok [])

let commands spin =
  let* one_round = round spin in
  let spins = List.concat (List.init spin.rounds (fun _ -> one_round)) in
  Ok (spins @ [ Wire.Wait { wait_ms = spin.settle_ms } ])

let where = action_name ^ " args: "

let direction_of_string = function
  | "clockwise" -> Some Clockwise
  | "anticlockwise" -> Some Anticlockwise
  | _ -> None

let direction_error name =
  Printf.sprintf
    "%sdirection must be \"clockwise\" or \"anticlockwise\", not %S." where name

let direction_of_args args =
  let* name = Json_field.string ~where "direction" args in
  Option.to_result ~none:(direction_error name) (direction_of_string name)

let at_least ~where least name n =
  if n >= least then Ok n
  else Error (Printf.sprintf "%s%s must be at least %d." where name least)

let int_or ~where ~default ~least name args =
  match Json_field.find name args with
  | None -> Ok default
  | Some _ ->
      Result.bind (Json_field.int ~where name args) (at_least ~where least name)

let of_args args =
  let* direction = direction_of_args args in
  let* rounds =
    Result.bind
      (Json_field.int ~where "rounds" args)
      (at_least ~where 1 "rounds")
  in
  let* step_ms =
    int_or ~where ~default:default_step_ms ~least:1 "step_ms" args
  in
  let* settle_ms =
    int_or ~where ~default:default_settle_ms ~least:0 "settle_ms" args
  in
  Ok { direction; rounds; step_ms; settle_ms }

let direction_name = function
  | Clockwise -> "clockwise"
  | Anticlockwise -> "anticlockwise"

let run steps spin =
  let* cmds = commands spin in
  steps.log
    (Printf.sprintf "SwSh cup: %d %s rounds of %d x %d ms, then %d ms."
       spin.rounds
       (direction_name spin.direction)
       steps_per_round spin.step_ms spin.settle_ms);
  steps.submit cmds;
  Ok ()

let action steps _ args =
  match of_args args with
  | Error msg -> Error (Failure.cause ~repeats:true "bad_args" msg)
  | Ok spin -> run steps spin

module Failure = Engine_run.Failure

type game_steps = {
  sweep : float -> int -> (bool, Failure.cause) result;
  throw_balls : unit -> (unit, Failure.cause) result;
  win_battle : unit -> (unit, Failure.cause) result;
  log : string -> unit;
}

let leg_ms = 1000
let up = 0.
let down = 180.
let headings = [ up; down ]
let ( let* ) = Result.bind
let heading_of_leg sweep leg = List.nth sweep (leg mod List.length sweep)

let no_battle max_legs =
  Error
    (Failure.cause "no_battle"
       (Printf.sprintf "no wild battle in %d legs of grass" max_legs))

let fight steps ~catch =
  let* () = if catch then steps.throw_balls () else Ok () in
  steps.win_battle ()

let rec run_from steps ~sweep ~catch ~battles ~max_legs ~won ~legs =
  if won >= battles then Ok ()
  else if legs >= max_legs then no_battle max_legs
  else
    let* met = steps.sweep (heading_of_leg sweep legs) leg_ms in
    if not met then
      run_from steps ~sweep ~catch ~battles ~max_legs ~won ~legs:(legs + 1)
    else (
      steps.log
        (Printf.sprintf "SwSh grass: battle %d of %d after %d legs." (won + 1)
           battles (legs + 1));
      let* () = fight steps ~catch in
      run_from steps ~sweep ~catch ~battles ~max_legs ~won:(won + 1) ~legs:0)

let enter_grass steps ~sweep ~catch ~battles ~max_legs (heading, ms) =
  let* met = steps.sweep heading ms in
  if not met then run_from steps ~sweep ~catch ~battles ~max_legs ~won:0 ~legs:0
  else (
    steps.log "SwSh grass: battle 1 on the way in.";
    let* () = fight steps ~catch in
    run_from steps ~sweep ~catch ~battles ~max_legs ~won:1 ~legs:0)

let run ?enter ?(catch = false) ?(sweep = headings) steps ~battles ~max_legs =
  let sweep = if sweep = [] then headings else sweep in
  match enter with
  | None -> run_from steps ~sweep ~catch ~battles ~max_legs ~won:0 ~legs:0
  | Some leg -> enter_grass steps ~sweep ~catch ~battles ~max_legs leg

let positive ~where name args =
  match Json_field.int ~where name args with
  | Ok n when n > 0 -> Ok n
  | Ok _ -> Error (where ^ name ^ " must be positive.")
  | Error _ as e -> e

let enter_of_args ~where args =
  match Json_field.find "enter" args with
  | None -> Ok None
  | Some (`List [ ((`Int _ | `Float _) as h); `Int ms ]) when ms > 0 ->
      let heading = match h with `Int d -> float_of_int d | `Float d -> d in
      Ok (Some (heading, ms))
  | Some _ -> Error (where ^ "enter must be [heading, ms].")

let degrees = function
  | `Int d -> Some (float_of_int d)
  | `Float d -> Some d
  | _ -> None

let sweep_of_args ~where args =
  match Json_field.find "sweep" args with
  | None | Some (`List []) -> Ok headings
  | Some (`List hs) -> (
      let parsed = List.filter_map degrees hs in
      match List.length parsed = List.length hs with
      | true -> Ok parsed
      | false -> Error (where ^ "sweep must be a list of headings."))
  | Some _ -> Error (where ^ "sweep must be a list of headings.")

let action steps _ args =
  let where = "grass_battles args: " in
  let parsed =
    let* battles = positive ~where "battles" args in
    let* max_legs = positive ~where "max_legs" args in
    let* enter = enter_of_args ~where args in
    let* catch = Json_field.bool_or ~where ~default:false "catch" args in
    let* sweep = sweep_of_args ~where args in
    Ok (battles, max_legs, enter, catch, sweep)
  in
  match parsed with
  | Error msg -> Error (Failure.cause ~repeats:true "bad_args" msg)
  | Ok (battles, max_legs, enter, catch, sweep) ->
      run ?enter ~catch ~sweep steps ~battles ~max_legs

module J = Json_field

type target = Species of string | Uncaught of string list

type t = {
  target : target;
  catches : int;
  fewest : int;
  max_encounters : int;
  max_balls : int;
  ball : string;
  pace : Grid_geometry.Direction.t;
  sweet_scent_slot : int option;
  skip_other_shinies : bool;
}

let balls =
  [
    "poke-ball";
    "great-ball";
    "ultra-ball";
    "luxury-ball";
    "master-ball";
    "safari-ball";
  ]

let default_ball = "poke-ball"
let shiny_ball = "luxury-ball"

(* The Safari Zone throws only its own balls: a run's --options ball (Dex
   Collection's Luxury Ball) leaves a Safari plan's ball alone. *)
let safari_ball = "safari-ball"
let default_catches = 1
let default_encounters = 20
let default_balls = 99
let max_catches = 999
let max_encounter_bound = 9999
let max_ball_bound = 999
let party_slots = 6
let ( let* ) = J.( let* )
let ( let+ ) = J.( let+ )

let bounded ~where name ~default ~max args =
  match J.find name args with
  | None -> Ok default
  | Some _ ->
      let* n = J.int ~where name args in
      if n < 1 || n > max then J.error "%s%s is %d, not 1..%d" where name n max
      else Ok n

let not_ported ~where args =
  J.iter_list
    (fun name ->
      if J.has name args then
        J.error "%s%s: the weakening move is not ported" where name
      else Ok ())
    [ "move"; "turns" ]

let species ~where args =
  let* species = J.string ~where "species" args in
  if species = "" then J.error "%sspecies is empty" where
  else Ok (Species species)

let target ~where args =
  match (J.has "species" args, J.has "uncaught" args) with
  | true, true -> J.error "%sspecies and uncaught: name one" where
  | false, true ->
      let* uncaught = J.field ~where "uncaught" args in
      let+ names = J.strings (where ^ "uncaught") uncaught in
      Uncaught names
  | _ -> species ~where args

let ball ~where ~default args =
  let* ball = J.string_opt ~where "ball" args in
  match ball with
  | None -> Ok default
  | Some b when List.mem b balls -> Ok b
  | Some b -> J.error "%sball is %s, not %s" where b (String.concat ", " balls)

let pace ~where args =
  if J.has "pace" args then Grid_maps.Grid_field.direction ~where "pace" args
  else Ok Grid_geometry.Direction.East

let sweet_scent_slot ~where args =
  if J.has "sweet_scent_slot" args then
    Result.map Option.some
      (bounded ~where "sweet_scent_slot" ~default:1 ~max:party_slots args)
  else Ok None

let fewest ~where ~catches args =
  if not (J.has "fewest" args) then Ok catches
  else
    let* n = J.int ~where "fewest" args in
    if n < 0 || n > catches then
      J.error "%sfewest is %d, not 0..%d" where n catches
    else Ok n

(* The fields are read last first, the order in which the decoder that raised
   read them, so args with two bad fields report the same one. *)
let read_with ~default ~where args =
  let* () = not_ported ~where args in
  let* skip_other_shinies =
    J.bool_or ~where ~default:false "skip_other_shinies" args
  in
  let* sweet_scent_slot = sweet_scent_slot ~where args in
  let* pace = pace ~where args in
  let* ball = ball ~where ~default args in
  let* max_balls =
    bounded ~where "balls" ~default:default_balls ~max:max_ball_bound args
  in
  let* max_encounters =
    bounded ~where "encounters" ~default:default_encounters
      ~max:max_encounter_bound args
  in
  let* catches =
    bounded ~where "catches" ~default:default_catches ~max:max_catches args
  in
  let* fewest = fewest ~where ~catches args in
  let+ target = target ~where args in
  {
    target;
    catches;
    fewest;
    max_encounters;
    max_balls;
    ball;
    pace;
    sweet_scent_slot;
    skip_other_shinies;
  }

let read = read_with ~default:default_ball

(* A hunt times its own encounter, so it has no use for the slot. *)
let read_hunt ~where args =
  if J.has "sweet_scent_slot" args then
    J.error "%ssweet_scent_slot is for the capture action only" where
  else read_with ~default:shiny_ball ~where args

let decode args = Action_args.decode ~action:"capture" read args
let decode_hunt ~action args = Action_args.decode ~action read_hunt args

let apply_options options t =
  let ball =
    match Run_options.find options "ball" with
    | Some b when List.mem b balls && t.ball <> safari_ball -> b
    | _ -> t.ball
  in
  let max_balls =
    match Run_options.int options "balls" with
    | Some n when n >= 1 && n <= max_ball_bound -> n
    | _ -> t.max_balls
  in
  { t with ball; max_balls }

let max_cal_ball_row = 20

let cal_ball_row ~where ~options args =
  let name = "cal_ball_row" in
  let allowed n = n >= 0 && n <= max_cal_ball_row in
  match (Run_options.int options name, J.find name args) with
  | Some n, _ when allowed n -> Ok (Some n)
  | _, None -> Ok None
  | _, Some _ ->
      let* n = J.int ~where name args in
      if allowed n then Ok (Some n)
      else J.error "%s%s is %d, not 0..%d" where name n max_cal_ball_row

let target_name = function Species s -> s | Uncaught _ -> "uncaught species"

let describe t =
  Printf.sprintf "%d %s, %d encounters, %d %s" t.catches (target_name t.target)
    t.max_encounters t.max_balls t.ball
  ^
  match t.sweet_scent_slot with
  | None -> ""
  | Some slot -> Printf.sprintf ", Sweet Scent by slot %d" slot

open Json_field

type member = { species : string; national_dex : int }
type team = member list
type slot_reading = { slot : int; reading : Icon_match.reading }

type verdict = {
  slots : slot_reading list;
  missing : member list;
  extra : slot_reading list;
}

let team_format = "gamepilot-home-team/1"

let member_of_json ~where o =
  let* species = string ~where "species" o in
  let* national_dex = int ~where "national_dex" o in
  if national_dex < 1 || national_dex > Icon_templates.last_national_dex then
    error "%snational_dex %d (%s) is not 1 to %d" where national_dex species
      Icon_templates.last_national_dex
  else Ok { species; national_dex }

let of_json json =
  let* o = as_object "team" json in
  let* format = string ~where:"team: " "format" o in
  if format <> team_format then
    error "team: format %S is not %S" format team_format
  else
    let* members = records ~where:"team: " "members" o member_of_json in
    if members = [] then error "team: no members" else Ok members

(* Remove the first member of that species; [None] when none is left. *)
let rec take_member national_dex = function
  | [] -> None
  | m :: rest when m.national_dex = national_dex -> Some rest
  | m :: rest ->
      Option.map (fun rest -> m :: rest) (take_member national_dex rest)

(* One slot against the members not yet matched. *)
let match_slot (left, extra) s =
  let taken =
    match s.reading with
    | Icon_match.Species g -> take_member g.national_dex left
    | Empty | Unknown _ -> None
  in
  match taken with Some left -> (left, extra) | None -> (left, s :: extra)

let check team slots =
  let left, extra = List.fold_left match_slot (team, []) slots in
  { slots; missing = left; extra = List.rev extra }

let holds v = v.missing = [] && v.extra = []
let member_text m = Printf.sprintf "%s (#%04d)" m.species m.national_dex
let member_of_dex team n = List.find_opt (fun m -> m.national_dex = n) team

let guess_text team (g : Icon_match.guess) =
  match member_of_dex team g.national_dex with
  | Some m ->
      Printf.sprintf "%s (#%04d %.3f, %+.3f)" m.species g.national_dex g.score
        g.margin
  | None -> Icon_match.reading_to_string (Species g)

let reading_text team = function
  | Icon_match.Species g -> guess_text team g
  | reading -> Icon_match.reading_to_string reading

let slot_text team s =
  Printf.sprintf "slot %d: %s" s.slot (reading_text team s.reading)

let report team v =
  let lines = List.map (slot_text team) v.slots in
  let missing =
    match v.missing with
    | [] -> []
    | ms -> [ "missing: " ^ String.concat ", " (List.map member_text ms) ]
  in
  let extra =
    match v.extra with
    | [] -> []
    | ss -> [ "extra: " ^ String.concat "; " (List.map (slot_text team) ss) ]
  in
  lines @ missing @ extra

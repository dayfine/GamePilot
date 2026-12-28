type side = Left | Right
type slope = Down | Up
type ground = Grass | Bare

type until =
  | Until_ground of ground
  | Until_heading of float
  | Until_landmark of string
  | Until_sight of string

type leg = {
  name : string;
  note : string option;
  headings_deg : float list;
  keep : side option;
  slope : slope option;
  drop : side list;
  confirm : string list;
  until : until;
}

type cue = { name : string; looks : string; read_by : string option }
type t = { legs : leg list; landmarks : cue list; sights : cue list }

let ( let* ) = Result.bind
let error format = Printf.ksprintf Result.error format

let rec each check = function
  | [] -> Ok ()
  | item :: rest ->
      let* () = check item in
      each check rest

(* All are looked up by name, each kind on its own. *)
let rec twice = function
  | [] -> None
  | name :: rest -> if List.mem name rest then Some name else twice rest

let check_names { legs; landmarks; sights } =
  let cues = List.map (fun (cue : cue) -> cue.name) in
  let legs = List.map (fun (leg : leg) -> leg.name) legs in
  match (twice legs, twice (cues landmarks), twice (cues sights)) with
  | Some name, _, _ -> error "two legs are named %S" name
  | None, Some name, _ -> error "two landmarks are named %S" name
  | None, None, Some name -> error "two sights are named %S" name
  | None, None, None -> Ok ()

let described ~leg ~kind cues name =
  match List.find_opt (fun (cue : cue) -> cue.name = name) cues with
  | None -> error "leg %S: the %s %S is not described" leg kind name
  | Some cue -> Ok cue

let described_and_read ~leg ~kind cues name =
  let* cue = described ~leg ~kind cues name in
  match cue.read_by with
  | Some _ -> Ok ()
  | None ->
      error "%s %S: read_by names no reader, but it ends the leg %S" kind name
        leg

let check_end t ~leg = function
  | Until_ground _ | Until_heading _ -> Ok ()
  | Until_landmark name ->
      described_and_read ~leg ~kind:"landmark" t.landmarks name
  | Until_sight name -> described_and_read ~leg ~kind:"sight" t.sights name

let check_leg t (leg : leg) =
  let confirms name =
    Result.map ignore
      (described ~leg:leg.name ~kind:"landmark" t.landmarks name)
  in
  let* () = each confirms leg.confirm in
  check_end t ~leg:leg.name leg.until

let names_it name (leg : leg) =
  List.mem name leg.confirm || leg.until = Until_landmark name

let check_landmark legs ({ name; _ } : cue) =
  if List.exists (names_it name) legs then Ok ()
  else error "landmark %S: no leg names it" name

let check t =
  let* () = check_names t in
  let* () = each (check_leg t) t.legs in
  each (check_landmark t.legs) t.landmarks

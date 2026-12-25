type share = At_least of float | At_most of float
type shows = Shows_grass of share | Shows_landmark of string

type until =
  | Until_grass of share
  | Until_heading of float
  | Until_sight of string

type leg = {
  name : string;
  note : string option;
  headings_deg : float list;
  shows : shows;
  until : until;
}

type route = { name : string; section : string; legs : leg list }

type landmark = {
  name : string;
  looks : string;
  read_by : string option;
  on_legs : string list;
}

type sight = { name : string; looks : string; read_by : string option }

type landmarks = {
  section : string;
  landmarks : landmark list;
  sights : sight list;
}

type mistake = In_route of string | In_landmarks of string

let ( let* ) = Result.bind
let in_route format = Printf.ksprintf (fun e -> Error (In_route e)) format

let in_landmarks format =
  Printf.ksprintf (fun e -> Error (In_landmarks e)) format

let rec each check = function
  | [] -> Ok ()
  | item :: rest ->
      let* () = check item in
      each check rest

(* All are looked up by name, each kind on its own. *)
let rec twice = function
  | [] -> None
  | name :: rest -> if List.mem name rest then Some name else twice rest

let check_names (route : route) { landmarks; sights; _ } =
  let legs = List.map (fun (l : leg) -> l.name) route.legs in
  let landmarks = List.map (fun (l : landmark) -> l.name) landmarks in
  let sights = List.map (fun (s : sight) -> s.name) sights in
  match (twice legs, twice landmarks, twice sights) with
  | Some name, _, _ -> in_route "two legs are named %S" name
  | None, Some name, _ -> in_landmarks "two landmarks are named %S" name
  | None, None, Some name -> in_landmarks "two sights are named %S" name
  | None, None, None -> Ok ()

let read ~leg ~kind name = function
  | Some _ -> Ok ()
  | None ->
      in_landmarks "%s %S: read_by names no reader, but the leg %S looks for it"
        kind name leg

let check_shown landmarks ~leg name =
  match List.find_opt (fun (l : landmark) -> l.name = name) landmarks with
  | None -> in_route "leg %S: the landmark %S is not described" leg name
  | Some landmark ->
      let* () = read ~leg ~kind:"landmark" name landmark.read_by in
      if List.mem leg landmark.on_legs then Ok ()
      else
        in_landmarks
          "landmark %S: the leg %S shows it, but on_legs leaves that leg out"
          name leg

let check_end sights ~leg name =
  match List.find_opt (fun (s : sight) -> s.name = name) sights with
  | None -> in_route "leg %S: the sight %S is not described" leg name
  | Some sight -> read ~leg ~kind:"sight" name sight.read_by

let check_leg { landmarks; sights; _ } (leg : leg) =
  let* () =
    match leg.shows with
    | Shows_grass _ -> Ok ()
    | Shows_landmark name -> check_shown landmarks ~leg:leg.name name
  in
  match leg.until with
  | Until_grass _ | Until_heading _ -> Ok ()
  | Until_sight name -> check_end sights ~leg:leg.name name

let check_landmark (route : route) (landmark : landmark) =
  let known name = List.exists (fun (l : leg) -> l.name = name) route.legs in
  match List.find_opt (fun name -> not (known name)) landmark.on_legs with
  | Some name ->
      in_landmarks "landmark %S: the route has no leg %S" landmark.name name
  | None -> Ok ()

let check (route : route) (known : landmarks) =
  if route.section <> known.section then
    in_route "the route is of section %S, the landmarks of %S" route.section
      known.section
  else
    let* () = check_names route known in
    let* () = each (check_leg known) route.legs in
    each (check_landmark route) known.landmarks

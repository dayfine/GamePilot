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

let ( let* ) = Result.bind
let error format = Printf.ksprintf Result.error format

let rec each check = function
  | [] -> Ok ()
  | item :: rest ->
      let* () = check item in
      each check rest

(* [readers]: each described name of this kind with what reads it. *)
let readable ~leg ~kind readers name =
  match List.assoc_opt name readers with
  | Some (Some _) -> Ok ()
  | Some None -> error "leg %S: nothing reads the %s %S" leg kind name
  | None -> error "leg %S: the %s %S is not described" leg kind name

let check_leg { landmarks; sights; _ } (leg : leg) =
  let* () =
    match leg.shows with
    | Shows_grass _ -> Ok ()
    | Shows_landmark name ->
        readable ~leg:leg.name ~kind:"landmark"
          (List.map (fun (l : landmark) -> (l.name, l.read_by)) landmarks)
          name
  in
  match leg.until with
  | Until_grass _ | Until_heading _ -> Ok ()
  | Until_sight name ->
      readable ~leg:leg.name ~kind:"sight"
        (List.map (fun (s : sight) -> (s.name, s.read_by)) sights)
        name

let check_landmark (route : route) (landmark : landmark) =
  let known name = List.exists (fun (l : leg) -> l.name = name) route.legs in
  match List.find_opt (fun name -> not (known name)) landmark.on_legs with
  | Some name -> error "landmark %S: the route has no leg %S" landmark.name name
  | None -> Ok ()

let check (route : route) (known : landmarks) =
  if route.section <> known.section then
    error "the route is of section %S, the landmarks of %S" route.section
      known.section
  else
    let* () = each (check_leg known) route.legs in
    each (check_landmark route) known.landmarks

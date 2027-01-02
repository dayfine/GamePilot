type side = Described_route.side = Left | Right
type slope = Described_route.slope = Down | Up
type ground = Described_route.ground = Grass | Bare
type go = Ahead | To_the of side
type toward = To of string | Pass of { landmark : string; on : side }
type neighbour = Wall | Drop | Fence | River
type beside = { left : neighbour option; right : neighbour option }
type scene = Dialog | Fade

type until =
  | In_sight of string
  | Passed of string
  | On_ground of { ground : ground; after : ground option }
  | Scene of scene

type leg = {
  name : string;
  note : string option;
  go : go;
  toward : toward option;
  keep : side option;
  slope : slope option;
  beside : beside;
  until : until;
}

type landmark = { name : string; looks : string; read_by : string }
type t = { legs : leg list; landmarks : landmark list; companions : bool }

let nothing_beside = { left = None; right = None }

let can_fall = function
  | Some (Drop | River) -> true
  | Some (Wall | Fence) | None -> false

let error format = Printf.ksprintf Result.error format

(* The first of them that is one. *)
let first_error checks =
  List.find_opt Result.is_error checks |> Option.value ~default:(Ok ())

let landmarks_of leg =
  let toward =
    match leg.toward with
    | Some (To name | Pass { landmark = name; _ }) -> [ name ]
    | None -> []
  in
  match leg.until with
  | In_sight name | Passed name -> toward @ [ name ]
  | On_ground _ | Scene _ -> toward

let led_from leg side =
  let neighbour =
    match side with Left -> leg.beside.left | Right -> leg.beside.right
  in
  match (neighbour, leg.until) with
  | Some Wall, _ | Some River, On_ground { ground = Bare; _ } -> neighbour
  | (Some (River | Drop | Fence) | None), _ -> None

let passes name leg =
  match leg.toward with
  | Some (Pass { landmark; _ }) -> landmark = name
  | Some (To _) | None -> false

let check_end leg =
  match leg.until with
  | Passed name when not (passes name leg) ->
      error "leg %S: it ends past %S, which it does not pass" leg.name name
  | On_ground { ground; after = Some after } when after = ground ->
      error "leg %S: it ends on the ground it must come from" leg.name
  | Passed _ | On_ground _ | In_sight _ | Scene _ -> Ok ()

let check_leg known leg =
  match List.find_opt (fun n -> not (List.mem n known)) (landmarks_of leg) with
  | Some name -> error "leg %S: the landmark %S is not described" leg.name name
  | None -> check_end leg

let check_named legs name =
  if List.exists (fun leg -> List.mem name (landmarks_of leg)) legs then Ok ()
  else error "landmark %S: no leg names it" name

let make ~legs ~landmarks =
  let known = List.map (fun (l : landmark) -> l.name) landmarks in
  let has_legs = if legs = [] then error "there are no legs" else Ok () in
  [
    has_legs;
    Named_once.check ~kind:"legs" (List.map (fun (l : leg) -> l.name) legs);
    Named_once.check ~kind:"landmarks" known;
  ]
  @ List.map (check_leg known) legs
  @ List.map (check_named legs) known
  |> first_error
  |> Result.map (fun () -> { legs; landmarks; companions = false })

let with_companions companions t = { t with companions }

module Failure = Engine_run.Failure

type game_steps = {
  face : float -> (unit, Failure.cause) result;
  talk : unit -> (unit, Failure.cause) result;
  log : string -> unit;
}

let none_faced faces =
  Failure.cause Mash_control.no_text_code
    (Printf.sprintf "A opened no dialog facing any of %s"
       (String.concat ", " (List.map (Printf.sprintf "%.0f") faces)))

let nobody_there = function
  | Error (c : Failure.cause) -> String.equal c.code Mash_control.no_text_code
  | Ok () -> false

let talk_facing steps heading =
  let result = Result.bind (steps.face heading) steps.talk in
  if nobody_there result then
    steps.log (Printf.sprintf "SwSh talk: nobody facing %.0f deg." heading);
  result

let run steps ~faces =
  let rec go = function
    | [] -> Error (none_faced faces)
    | heading :: rest ->
        let result = talk_facing steps heading in
        if nobody_there result then go rest else result
  in
  if faces = [] then steps.talk () else go faces

let heading_of_json = function
  | `Int d -> Ok (float_of_int d)
  | `Float d -> Ok d
  | _ -> Error "face holds a non-number."

let faces_of_args obj =
  match Json_field.find "face" obj with
  | None -> Ok []
  | Some (`List items) -> Json_field.map_list heading_of_json items
  | Some _ -> Error "face is not a list."

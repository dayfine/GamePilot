module Failure = Engine_run.Failure

type talk = Talked | Nobody_there

type game_steps = {
  face : float -> (unit, Failure.cause) result;
  talk : unit -> (talk, Failure.cause) result;
  log : string -> unit;
}

let no_text_code = "talk_no_text"

let none_faced faces =
  Failure.cause no_text_code
    (Printf.sprintf "A opened no dialog facing any of %s"
       (String.concat ", " (List.map (Printf.sprintf "%.0f") faces)))

let talk_facing steps heading =
  let result = Result.bind (steps.face heading) steps.talk in
  if result = Ok Nobody_there then
    steps.log (Printf.sprintf "SwSh talk: nobody facing %.0f deg." heading);
  result

let run steps ~faces =
  let rec go = function
    | [] -> Error (none_faced faces)
    | heading :: rest -> (
        match talk_facing steps heading with
        | Ok Talked -> Ok ()
        | Ok Nobody_there -> go rest
        | Error _ as e -> e)
  in
  match faces with
  | [] -> (
      match steps.talk () with
      | Ok Talked -> Ok ()
      | Ok Nobody_there -> Error (none_faced [])
      | Error _ as e -> e)
  | _ -> go faces

let heading_of_json = function
  | `Int d -> Ok (float_of_int d)
  | `Float d -> Ok d
  | _ -> Error "face holds a non-number."

let faces_of_args obj =
  match Json_field.find "face" obj with
  | None -> Ok []
  | Some (`List items) -> Json_field.map_list heading_of_json items
  | Some _ -> Error "face is not a list."

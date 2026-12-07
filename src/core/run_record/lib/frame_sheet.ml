type frame = { file : string; t_ms : float; step : string; why : string }

let ( let* ) = Result.bind

let string_field fields k =
  match List.assoc_opt k fields with Some (`String s) -> s | _ -> ""

let number_field fields k =
  match List.assoc_opt k fields with
  | Some (`Float f) -> Some f
  | Some (`Int i) -> Some (float_of_int i)
  | _ -> None

let frame_of_fields fields =
  let str = string_field fields in
  match (str "file", number_field fields "t_ms") with
  | "", _ | _, None -> None
  | file, Some t_ms -> Some { file; t_ms; step = str "step"; why = str "why" }

let frame_of_json = function
  | `Assoc fields -> frame_of_fields fields
  | _ -> None

let of_index text =
  let lines =
    String.split_on_char '\n' text
    |> List.mapi (fun i l -> (i + 1, String.trim l))
    |> List.filter (fun (_, l) -> l <> "")
  in
  List.fold_left
    (fun acc (n, line) ->
      let* frames = acc in
      let bad = Printf.sprintf "index.jsonl line %d is not a frame" n in
      let* json =
        Result.map_error (fun _ -> bad) (Repo_io.Json_file.of_string line)
      in
      match frame_of_json json with
      | Some f -> Ok (f :: frames)
      | None -> Error bad)
    (Ok []) lines
  |> Result.map List.rev

type window = {
  every_s : float option;
  from_s : float option;
  to_s : float option;
  max : int;
}

let ms_per_s = 1000.
let s_per_min = 60

let inside w f =
  let s = f.t_ms /. ms_per_s in
  Option.fold ~none:true ~some:(fun from -> s >= from) w.from_s
  && Option.fold ~none:true ~some:(fun until -> s <= until) w.to_s

(* The stride that fits the frames' span into [max] frames. *)
let fitted_every_ms w frames =
  match (frames, List.rev frames) with
  | first :: _, last :: _ when w.max > 1 ->
      (last.t_ms -. first.t_ms) /. float_of_int (w.max - 1)
  | _ -> Float.infinity

let pick w frames =
  let frames = List.filter (inside w) frames in
  let every_ms =
    match w.every_s with
    | Some s -> s *. ms_per_s
    | None -> fitted_every_ms w frames
  in
  List.fold_left
    (fun (picked, next_ms) f ->
      if f.t_ms >= next_ms then (f :: picked, f.t_ms +. every_ms)
      else (picked, next_ms))
    ([], Float.neg_infinity) frames
  |> fst |> List.rev
  |> List.filteri (fun i _ -> i < w.max)

let label f =
  let s = int_of_float (f.t_ms /. ms_per_s) in
  let time = Printf.sprintf "%d:%02d" (s / s_per_min) (s mod s_per_min) in
  String.concat " "
    (List.filter (( <> ) "")
       [ time; f.step; (if f.why = "tick" then "" else f.why) ])

(* GamePilot's own: the rolling calibration's misses kept across runs, in
   console-calibration terms. *)

type sample = {
  boot_offset_ms : float;
  ingame_offset : int;
  recorded_at_s : float;
  candidates : (float * int) list;
}

type t = sample list

type miss = {
  boot_shift_ms : float;
  ingame_shift : int;
  candidate_shifts : (float * int) list;
  window_size : int;
}

let ( let* ) = Result.bind
let max_samples = Rolling_calibrator.max_history_length
let seconds_per_day = 86_400.0
let max_age_days = 14.0
let max_age_s = max_age_days *. seconds_per_day
let take n = List.filteri (fun i _ -> i < n)

let fresh ~now_s t =
  take max_samples
    (List.filter (fun s -> now_s -. s.recorded_at_s <= max_age_s) t)

let shifted ~boot_ms ~ingame (b, i) = (b +. float_of_int boot_ms, i + ingame)

let add ~now_s ~boot_offset_ms ~ingame_offset miss t =
  let sample =
    {
      boot_offset_ms = float_of_int boot_offset_ms +. miss.boot_shift_ms;
      ingame_offset = ingame_offset + miss.ingame_shift;
      recorded_at_s = now_s;
      candidates =
        List.map
          (shifted ~boot_ms:boot_offset_ms ~ingame:ingame_offset)
          miss.candidate_shifts;
    }
  in
  let kept = min max_samples (max 1 miss.window_size) in
  take kept (sample :: fresh ~now_s t)

let in_run ~boot_base_ms ~ingame_base s =
  let shift = shifted ~boot_ms:boot_base_ms ~ingame:ingame_base in
  let boot, ingame = shift (s.boot_offset_ms, s.ingame_offset) in
  {
    Rolling_calibrator.implied_boot_offset_ms = boot;
    implied_ingame_offset = ingame;
    candidates = List.map shift s.candidates;
  }

let window ~boot_base_ms ~ingame_base t =
  List.map (in_run ~boot_base_ms ~ingame_base) t

let candidate_to_json (b, i) = `List [ `Float b; `Int i ]

let sample_to_json s =
  let candidates =
    match s.candidates with
    | [] -> []
    | cs -> [ ("candidates", `List (List.map candidate_to_json cs)) ]
  in
  `Assoc
    ([
       ("boot_offset_ms", `Float s.boot_offset_ms);
       ("ingame_offset", `Int s.ingame_offset);
       ("recorded_at_s", `Float s.recorded_at_s);
     ]
    @ candidates)

let to_json t = `List (List.map sample_to_json t)

let number_field ~ctx fields name =
  match List.assoc_opt name fields with
  | Some (`Float f) -> Ok f
  | Some (`Int n) -> Ok (float_of_int n)
  | Some _ -> Error (Printf.sprintf "%s.%s must be a number" ctx name)
  | None -> Error (Printf.sprintf "%s: missing %s" ctx name)

let number = function
  | `Float f -> Some f
  | `Int n -> Some (float_of_int n)
  | _ -> None

let candidate_of_json ~ctx j =
  let pair = function
    | `List [ b; `Int i ] -> Option.map (fun b -> (b, i)) (number b)
    | _ -> None
  in
  Option.to_result
    ~none:(ctx ^ ".candidates[] must be a [boot_offset_ms, ingame_offset] pair")
    (pair j)

let candidates_of_json ~ctx fields =
  match List.assoc_opt "candidates" fields with
  | None -> Ok []
  | Some (`List items) -> Json_field.map_list (candidate_of_json ~ctx) items
  | Some _ -> Error (ctx ^ ".candidates must be a JSON list")

let sample_of_json ~ctx j =
  let* fields = Json_field.as_object ctx j in
  let* boot_offset_ms = number_field ~ctx fields "boot_offset_ms" in
  let* ingame_offset =
    Json_field.int ~where:(ctx ^ ": ") "ingame_offset" fields
  in
  let* recorded_at_s = number_field ~ctx fields "recorded_at_s" in
  let* candidates = candidates_of_json ~ctx fields in
  Ok { boot_offset_ms; ingame_offset; recorded_at_s; candidates }

let cons_sample ~ctx item acc =
  let* rest = acc in
  let* s = sample_of_json ~ctx item in
  Ok (s :: rest)

let of_json ~ctx = function
  | `List items -> List.fold_right (cons_sample ~ctx:(ctx ^ "[]")) items (Ok [])
  | _ -> Error (ctx ^ " must be a JSON list")

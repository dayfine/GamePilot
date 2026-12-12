(* GamePilot's own: the rolling calibration's misses kept across runs, in
   console-calibration terms. *)

type sample = {
  boot_offset_ms : float;
  ingame_offset : int;
  recorded_at_s : float;
}

type t = sample list
type miss = { boot_shift_ms : float; ingame_shift : int; window : int }

let ( let* ) = Result.bind
let max_samples = Rolling_calibrator.max_history_length
let seconds_per_day = 86_400.0
let max_age_days = 14.0
let max_age_s = max_age_days *. seconds_per_day

let rec take n = function
  | [] -> []
  | _ when n <= 0 -> []
  | x :: xs -> x :: take (n - 1) xs

let fresh ~now_s t =
  take max_samples
    (List.filter (fun s -> now_s -. s.recorded_at_s <= max_age_s) t)

let add ~now_s ~boot_offset_ms ~ingame_offset miss t =
  let sample =
    {
      boot_offset_ms = float_of_int boot_offset_ms +. miss.boot_shift_ms;
      ingame_offset = ingame_offset + miss.ingame_shift;
      recorded_at_s = now_s;
    }
  in
  take (max 1 miss.window) (sample :: fresh ~now_s t)

let window ~boot_base_ms ~ingame_base t =
  List.map
    (fun s ->
      {
        Rolling_calibrator.implied_boot_offset_ms =
          s.boot_offset_ms +. float_of_int boot_base_ms;
        implied_ingame_offset = s.ingame_offset + ingame_base;
      })
    t

let sample_to_json s =
  `Assoc
    [
      ("boot_offset_ms", `Float s.boot_offset_ms);
      ("ingame_offset", `Int s.ingame_offset);
      ("recorded_at_s", `Float s.recorded_at_s);
    ]

let to_json t = `List (List.map sample_to_json t)

let number_field ~ctx fields name =
  match List.assoc_opt name fields with
  | Some (`Float f) -> Ok f
  | Some (`Int n) -> Ok (float_of_int n)
  | Some _ -> Error (Printf.sprintf "%s.%s must be a number" ctx name)
  | None -> Error (Printf.sprintf "%s: missing %s" ctx name)

let int_field ~ctx fields name =
  match List.assoc_opt name fields with
  | Some (`Int n) -> Ok n
  | Some _ -> Error (Printf.sprintf "%s.%s must be an integer" ctx name)
  | None -> Error (Printf.sprintf "%s: missing %s" ctx name)

let sample_of_json ~ctx = function
  | `Assoc fields ->
      let* boot_offset_ms = number_field ~ctx fields "boot_offset_ms" in
      let* ingame_offset = int_field ~ctx fields "ingame_offset" in
      let* recorded_at_s = number_field ~ctx fields "recorded_at_s" in
      Ok { boot_offset_ms; ingame_offset; recorded_at_s }
  | _ -> Error (ctx ^ ": expected a JSON object")

let cons_sample ~ctx item acc =
  let* rest = acc in
  let* s = sample_of_json ~ctx item in
  Ok (s :: rest)

let of_json ~ctx = function
  | `List items -> List.fold_right (cons_sample ~ctx:(ctx ^ "[]")) items (Ok [])
  | _ -> Error (ctx ^ " must be a JSON list")

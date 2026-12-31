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

module J = Json_field

let candidate_of_json ~ctx = function
  | `List [ b; `Int i ] ->
      Result.map (fun b -> (b, i)) (J.number_value (ctx ^ ".candidates[]") b)
  | _ ->
      J.error "%s.candidates[] must be a [boot_offset_ms, ingame_offset] pair"
        ctx

let candidates_of_json ~ctx fields =
  let* items = J.list_opt ~where:(ctx ^ ".") "candidates" fields in
  J.map_list (candidate_of_json ~ctx) (Option.value ~default:[] items)

let sample_of_json ~ctx j =
  let* fields = J.as_object ctx j in
  let where = ctx ^ "." in
  let* boot_offset_ms = J.number ~where "boot_offset_ms" fields in
  let* ingame_offset = J.int ~where "ingame_offset" fields in
  let* recorded_at_s = J.number ~where "recorded_at_s" fields in
  let* candidates = candidates_of_json ~ctx fields in
  Ok { boot_offset_ms; ingame_offset; recorded_at_s; candidates }

let of_json ~ctx = function
  | `List items -> J.map_list (sample_of_json ~ctx:(ctx ^ "[]")) items
  | _ -> J.error "%s must be a JSON list" ctx

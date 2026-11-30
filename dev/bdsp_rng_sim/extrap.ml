(* Extrapolation error of a linear tick fit: in each window, fit the blinks in
   [t0, t0 + fit_s] (as the re-identifier's fitted tick would), then predict
   every later blink in the window; prints horizon (s after the last fitted
   blink) and error (s). Pooled over all windows given. *)
module BE = Bdsp_rng.Blink_extraction

let re_t = Str.regexp {|"seq":[0-9]+,"t_ms":\([0-9.]+\)|}
let re_s = Str.regexp {|"bdsp_eye_chamber":{"kind":"core.template_ncc@1","score":\([-0-9.e]+\)|}

let samples file =
  In_channel.with_open_text file In_channel.input_all
  |> String.split_on_char '\n'
  |> List.filter_map (fun l ->
         match Str.search_forward re_s l 0 with
         | exception Not_found -> None
         | _ -> (
             let score = float_of_string (Str.matched_group 1 l) in
             match Str.search_forward re_t l 0 with
             | exception Not_found -> None
             | _ -> Some { BE.timestamp = float_of_string (Str.matched_group 1 l) /. 1000.; score }))

let () =
  let fit_s = float_of_string Sys.argv.(1) in
  for i = 2 to Array.length Sys.argv - 1 do
    let s = samples Sys.argv.(i) in
    let origin = (List.hd s).timestamp in
    let ev = BE.group_blinks (BE.extract_blinks ~origin s ~threshold:0.20) in
    (* drop the second of two events on one tick (split double blinks) *)
    let p0 = (Option.get (BE.fit_tick_period ev)).period_seconds in
    let t0 = (List.hd ev).seconds in
    let tick e = Float.round ((e -. t0) /. p0) in
    let rec dedup = function
      | a :: b :: r when tick b = tick a -> dedup (a :: r)
      | a :: r -> a :: dedup r | [] -> [] in
    let ts = dedup (List.map (fun (e : BE.blink_event) -> e.seconds) ev) in
    let fitset = List.filter (fun t -> t -. t0 <= fit_s) ts in
    let rest = List.filter (fun t -> t -. t0 > fit_s) ts in
    if List.length fitset >= 5 && rest <> [] then begin
      (* the code's gap fit on the fitted part, as the anchor would carry *)
      let evs = List.map (fun t -> { BE.seconds = t; blink_type = Bdsp_rng.Blink_model.Single }) fitset in
      let p = (Option.get (BE.fit_tick_period evs)).period_seconds in
      let last = List.nth fitset (List.length fitset - 1) in
      List.iter (fun t ->
        let k = Float.round ((t -. last) /. p) in
        (* the true tick count from the window-wide fit *)
        let k_true = tick t -. tick last in
        Printf.printf "%s %.1f %+.3f %s\n" (Filename.basename Sys.argv.(i)) (t -. last)
          (t -. last -. (k_true *. p)) (if k <> k_true then "SLIP" else ""))
        rest
    end
  done

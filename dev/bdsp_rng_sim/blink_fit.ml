(* Per re-identification window: observed blink times, the code's gap fit of
   the tick, an OLS fit over tick indices, its standard error and residuals. *)
module BE = Bdsp_rng.Blink_extraction

let re_t = Str.regexp {|"seq":[0-9]+,"t_ms":\([0-9.]+\)|}
let re_s = Str.regexp {|"bdsp_eye_chamber":{"kind":"core.template_ncc@1","score":\([-0-9.e]+\)|}

let samples file =
  In_channel.with_open_text file In_channel.input_all
  |> String.split_on_char '\n'
  |> List.filter_map (fun l ->
         match (Str.search_forward re_s l 0, ()) with
         | exception Not_found -> None
         | _ ->
             let score = float_of_string (Str.matched_group 1 l) in
             (match Str.search_forward re_t l 0 with
              | exception Not_found -> None
              | _ -> Some { BE.timestamp = float_of_string (Str.matched_group 1 l) /. 1000.; score }))

let ols xs ys =
  let n = float_of_int (Array.length xs) in
  let mx = Array.fold_left ( +. ) 0. xs /. n and my = Array.fold_left ( +. ) 0. ys /. n in
  let sxx = ref 0. and sxy = ref 0. in
  Array.iteri (fun i x -> sxx := !sxx +. ((x -. mx) ** 2.); sxy := !sxy +. ((x -. mx) *. (ys.(i) -. my))) xs;
  let b = !sxy /. !sxx in
  let a = my -. (b *. mx) in
  let res = Array.mapi (fun i x -> ys.(i) -. a -. (b *. x)) xs in
  let ss = Array.fold_left (fun s r -> s +. (r *. r)) 0. res in
  let sig_ = sqrt (ss /. (n -. 2.)) in
  (a, b, sig_ /. sqrt !sxx, sig_, res)

let () =
  for i = 1 to Array.length Sys.argv - 1 do
    let f = Sys.argv.(i) in
    let s = samples f in
    let origin = (List.hd s).timestamp in
    let ev = BE.group_blinks (BE.extract_blinks ~origin s ~threshold:0.20) in
    let fit = Option.get (BE.fit_tick_period ev) in
    let p = fit.period_seconds in
    let t0 = (List.hd ev).seconds in
    let ys = Array.of_list (List.map (fun (e : BE.blink_event) -> e.seconds) ev) in
    let xs = Array.map (fun y -> Float.round ((y -. t0) /. p)) ys in
    let _, b, se, sg, res = ols xs ys in
    let worst = Array.fold_left (fun m r -> Float.max m (Float.abs r)) 0. res in
    Printf.printf "%-22s n=%2d span=%6.1fs ticks=%4.0f gapfit=%.4f ols=%.5f se=%.5f resid_sd=%.3fs worst=%.3fs\n"
      (Filename.basename f) (Array.length ys) (ys.(Array.length ys - 1) -. t0) xs.(Array.length xs - 1) p b se sg worst;
    let n = Array.length xs in
    let h = n / 2 in
    if n >= 10 then begin
      let sub a b = (Array.sub xs a (b - a), Array.sub ys a (b - a)) in
      let x1, y1 = sub 0 (h + 1) and x2, y2 = sub h n in
      let _, b1, se1, _, _ = ols x1 y1 and _, b2, se2, _, _ = ols x2 y2 in
      Printf.printf "    halves: %.5f+-%.5f | %.5f+-%.5f  diff=%+.2fms (%.1f sigma)\n" b1 se1 b2 se2
        ((b2 -. b1) *. 1000.) ((b2 -. b1) /. sqrt ((se1 *. se1) +. (se2 *. se2)))
    end;
    if Array.length Sys.argv = 2 then Array.iteri (fun i r -> Printf.printf "  k=%4.0f t=%7.2f r=%+.3f\n" xs.(i) ys.(i) r) res
  done

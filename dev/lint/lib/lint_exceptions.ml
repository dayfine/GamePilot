type entry = { check : string; path : string; reason : string; line : int }

let parse_line line text =
  match String.split_on_char ' ' text |> List.filter (fun w -> w <> "") with
  | check :: path :: (_ :: _ as reason) ->
      Ok { check; path; reason = String.concat " " reason; line }
  | _ -> Error (Printf.sprintf "line %d: expected 'CHECK PATH REASON...'" line)

let parse_text_line line text =
  let t = String.trim text in
  if t = "" || t.[0] = '#' then Ok None
  else Result.map Option.some (parse_line line t)

let parse text =
  let step (result, line) raw =
    let add entries = function None -> entries | Some e -> e :: entries in
    let next entries = Result.map (add entries) (parse_text_line line raw) in
    (Result.bind result next, line + 1)
  in
  let result, _ =
    List.fold_left step (Ok [], 1) (String.split_on_char '\n' text)
  in
  Result.map List.rev result

let covers e (f : Finding.t) =
  e.check = f.check
  && (f.path = e.path || String.starts_with ~prefix:(e.path ^ "/") f.path)

let stale_finding ~file e =
  let message =
    Printf.sprintf "'%s %s' waives nothing; remove it" e.check e.path
  in
  Finding.error ~check:"exceptions" ~path:file ~line:e.line message

let touched_interface_doc changed (f : Finding.t) =
  f.check = "interface_docs"
  && (not (Changed_lines.is_all changed))
  && Changed_lines.touches changed ~path:f.path ~first:f.line ~last:f.line

let count_check check entries =
  List.length (List.filter (fun e -> e.check = check) entries)

let cap_finding ~file active (check, cap) =
  let count = count_check check active in
  if count <= cap then None
  else
    let message =
      Printf.sprintf "'%s' has %d active waivers (max_waivers %d)" check count
        cap
    in
    Some (Finding.error ~check:"exceptions" ~path:file ~line:0 message)

let apply ?(changed = Changed_lines.all) ?(max_waivers = []) ~file entries
    findings =
  let waived f =
    (not (touched_interface_doc changed f))
    && List.exists (fun e -> covers e f) entries
  in
  let waives_nothing e = not (List.exists (covers e) findings) in
  let active, stale =
    List.partition (fun e -> not (waives_nothing e)) entries
  in
  let kept = List.filter (fun f -> not (waived f)) findings in
  let cap_findings = List.filter_map (cap_finding ~file active) max_waivers in
  kept @ List.map (stale_finding ~file) stale @ cap_findings

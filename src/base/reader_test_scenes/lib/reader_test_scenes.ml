type scene_frame = {
  theme : string;
  name : string;
  path : string;
  probes : (string * Wire.probe_result) list;
}

type partition = {
  in_theme : scene_frame list;
  other_themes : scene_frame list;
}

type allow_entry = { theme : string; name : string; reason : string }

type theme_error =
  | Empty_theme of string
  | Missing_expectation of scene_frame
  | Unknown_expectation of string
  | Duplicate_expectation of string
  | Check_failed of { frame : scene_frame; detail : string }

type cross_theme_error =
  | Unexpected_match of { frame : scene_frame; reading : string }
  | Stale_allowlist of allow_entry
  | Blank_allowlist_reason of allow_entry

let strip_dot_slash path =
  if String.starts_with ~prefix:"./" path then
    String.sub path 2 (String.length path - 2)
  else path

let valid_segment seg = seg <> "" && seg <> "." && seg <> ".."

let parse_scene_frame (path, probes) =
  match String.split_on_char '/' (strip_dot_slash path) with
  | [ theme; file ] when valid_segment theme && valid_segment file ->
      let name = Filename.remove_extension file in
      if name = "" then
        Error (Printf.sprintf "scene frame %S has an empty stem" path)
      else Ok { theme; name; path; probes }
  | _ ->
      Error (Printf.sprintf "expected <theme>/<file> scene path, got %S" path)

let rec parse_all acc = function
  | [] -> Ok (List.rev acc)
  | item :: rest -> (
      match parse_scene_frame item with
      | Ok frame -> parse_all (frame :: acc) rest
      | Error _ as err -> err)

let load_scenes path =
  match Wire.read_image_probes path with
  | Error msg -> Error (Printf.sprintf "%s: %s" path msg)
  | Ok entries -> parse_all [] entries

let theme_frames ~theme frames =
  let in_theme, other_themes =
    List.partition (fun (frame : scene_frame) -> frame.theme = theme) frames
  in
  { in_theme; other_themes }

let duplicate_names names =
  let seen = Hashtbl.create (List.length names) in
  let reported = Hashtbl.create (List.length names) in
  List.filter
    (fun name ->
      if Hashtbl.mem seen name then
        if Hashtbl.mem reported name then false
        else (
          Hashtbl.replace reported name ();
          true)
      else (
        Hashtbl.replace seen name ();
        false))
    names

let check_frame_expectation expected check (frame : scene_frame) =
  match List.assoc_opt frame.name expected with
  | None -> Some (Missing_expectation frame)
  | Some want -> (
      match check frame want with
      | Ok () -> None
      | Error detail -> Some (Check_failed { frame; detail }))

let check_theme ~theme ~frames ~expected ~check =
  let { in_theme; _ } = theme_frames ~theme frames in
  let empty_err = if in_theme = [] then [ Empty_theme theme ] else [] in
  let dup_errs =
    List.map
      (fun name -> Duplicate_expectation name)
      (duplicate_names (List.map fst expected))
  in
  let frame_names = List.map (fun (f : scene_frame) -> f.name) in_theme in
  let unknown_errs =
    List.filter_map
      (fun (name, _) ->
        if List.mem name frame_names then None
        else Some (Unknown_expectation name))
      expected
  in
  let frame_errs =
    List.filter_map (check_frame_expectation expected check) in_theme
  in
  match empty_err @ dup_errs @ unknown_errs @ frame_errs with
  | [] -> Ok ()
  | errs -> Error errs

let same_allow_frame (entry : allow_entry) (frame : scene_frame) =
  entry.theme = frame.theme && entry.name = frame.name

let check_allow_entry readings entry =
  let reason_err =
    if String.trim entry.reason = "" then [ Blank_allowlist_reason entry ]
    else []
  in
  let matched =
    List.exists
      (fun (frame, reading) ->
        same_allow_frame entry frame && Option.is_some reading)
      readings
  in
  let stale_err = if matched then [] else [ Stale_allowlist entry ] in
  reason_err @ stale_err

let unexpected_match allowlist (frame, reading) =
  match reading with
  | None -> None
  | Some text ->
      if List.exists (fun e -> same_allow_frame e frame) allowlist then None
      else Some (Unexpected_match { frame; reading = text })

let check_cross_theme ~theme ~frames ?(allowlist = []) ~read () =
  let { other_themes; _ } = theme_frames ~theme frames in
  let readings = List.map (fun frame -> (frame, read frame)) other_themes in
  let allow_errs = List.concat_map (check_allow_entry readings) allowlist in
  let unexpected_errs = List.filter_map (unexpected_match allowlist) readings in
  match allow_errs @ unexpected_errs with [] -> Ok () | errs -> Error errs

let format_theme_error = function
  | Empty_theme theme -> Printf.sprintf "theme %S has no frames" theme
  | Missing_expectation f ->
      Printf.sprintf "%s (%s): missing expectation" f.path f.name
  | Unknown_expectation name ->
      Printf.sprintf "%s: expectation names no frame in theme" name
  | Duplicate_expectation name ->
      Printf.sprintf "%s: duplicate expectation" name
  | Check_failed { frame; detail } -> Printf.sprintf "%s: %s" frame.path detail

let format_cross_theme_error = function
  | Unexpected_match { frame; reading } ->
      Printf.sprintf "%s: unexpected cross-theme match (%s)" frame.path reading
  | Stale_allowlist entry ->
      Printf.sprintf "%s/%s: stale allowlist entry (not matched or missing)"
        entry.theme entry.name
  | Blank_allowlist_reason entry ->
      Printf.sprintf "%s/%s: allowlist entry must include a non-empty reason"
        entry.theme entry.name

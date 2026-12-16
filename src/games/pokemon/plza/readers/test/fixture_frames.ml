(* The recorded probe results of the PLZA frames (regen_fixture.sh), as the
   measurements a reader takes: fixtures/<folder>.probes.jsonl by frame
   ("<folder>/<frame>", no extension), every shifted frame of
   fixtures/<folder>.shifted.probes.jsonl (one shift per frame) with the frame
   it shifts, and each frame's second read
   (fixtures/<folder>.second.probes.jsonl, and for the shifted frames
   fixtures/<folder>.shifted.second.probes.jsonl). One file of each kind per image
   folder, so regenerating one folder rewrites only its own files. *)

(* A fixture's kind: what follows its folder's name, "" (the frames),
   ".shifted", ".second" or ".shifted.second". Folder names have no dot. *)
let kind_of stem =
  match String.index_opt stem '.' with
  | Some i -> String.sub stem i (String.length stem - i)
  | None -> ""

let folder_of stem =
  match String.index_opt stem '.' with
  | Some i -> String.sub stem 0 i
  | None -> stem

let scenes =
  match Reader_test_scenes.load_scenes "fixtures/scenes.probes.jsonl" with
  | Ok frames -> frames
  | Error msg -> failwith msg

let scene_themes =
  List.sort_uniq String.compare
    (List.map (fun (f : Reader_test_scenes.scene_frame) -> f.theme) scenes)

(* Every legacy fixtures/<folder><kind>.probes.jsonl, in file name order.
   Scene fixtures (scenes.probes.jsonl and <theme>.shifted.probes.jsonl for
   themes in scenes/) are loaded through [scenes] and per-theme helpers. *)
let fixtures kind =
  Sys.readdir "fixtures" |> Array.to_list |> List.sort String.compare
  |> List.filter (fun file ->
         match Filename.chop_suffix_opt ~suffix:".probes.jsonl" file with
         | Some stem ->
             stem <> "scenes"
             && kind_of stem = kind
             && not (List.mem (folder_of stem) scene_themes)
         | None -> false)
  |> List.concat_map (fun file ->
         Image_probe_fixtures.read_image_probes
           (Filename.concat "fixtures" file))

let frames = fixtures ""
let shifted = fixtures ".shifted"
let measurements probes : Wire.frame = { seq = 1; t_ms = 0.; probes }

(* fixtures/<folder>.second.probes.jsonl: a two-frame read's second frame. *)
let seconds = fixtures ".second"

(* "./<folder>/<frame>.<ext>" to "<folder>/<frame>". *)
let frame_name path =
  match String.split_on_char '/' (Filename.remove_extension path) with
  | [ "."; folder; frame ] -> folder ^ "/" ^ frame
  | _ -> failwith ("not ./<folder>/<frame>: " ^ path)

let frame name =
  match List.find_opt (fun (path, _) -> frame_name path = name) frames with
  | Some (_, probes) -> measurements probes
  | None -> (
      match
        List.find_opt
          (fun (f : Reader_test_scenes.scene_frame) ->
            f.theme ^ "/" ^ f.name = name)
          scenes
      with
      | Some f -> measurements f.probes
      | None -> failwith ("no frame " ^ name ^ " in fixtures/*.probes.jsonl"))

let second name =
  Option.map
    (fun (_, probes) -> measurements probes)
    (List.find_opt (fun (path, _) -> frame_name path = name) seconds)

(* "./<shift>/<folder>/<frame>.png" to its shift and "<folder>/<frame>". *)
let shift_and_frame path =
  match String.split_on_char '/' (Filename.remove_extension path) with
  | [ "."; shift; folder; frame ] -> (shift, folder ^ "/" ^ frame)
  | _ -> failwith ("not ./<shift>/<folder>/<frame>: " ^ path)

(* The shifted frames a reader is known to miss, as the fork's bounds have
   it: the wild battle at the zone's pillar shows no trainer's balls, and at
   brightness 0.9 its stat markers' triangle falls under the fork's blue 225
   (Battle_hud); at brightness 1.1 the first ZL frame of Andi's battle loses
   Tackle's ring to the pavement around it (Move_symbols); the fork's alert eye
   frames: at brightness 0.9 Zone 20's bar loses its last empty slot to the
   dark ground (Party_bar), and the translucent eye of Zone 6, the bar's first
   frame (51 under the bound 60 unshifted), scores over 60 with blue up or
   green down 12 (Alert_eye); and 03.09's Bunnelby battle (a 640x360 run
   frame scaled up) loses the hints under the party bar at brightness 1.1
   (Controls_hint); 03.10's Scatterbug under ZL (also a scaled-up run frame)
   gains a move symbol and the party bar at brightness 0.9 (Move_symbols,
   Party_bar). *)
let known_misses =
  [
    ("battle-hud/it-0308b-zone-pillar-wild-battle", "bright90");
    ("move-symbols/0303-andi-zl-held-1", "bright110");
    ("alert-eye/zone-20-dedenne-alakazam-alert-true", "bright90");
    ("alert-eye/zone-6-translucent-1-true", "bplus12");
    ("alert-eye/zone-6-translucent-1-true", "gminus12");
    ("alert-eye/en-0307-bunnelby-battle-113-360p", "bright110");
    ("lock-plate/en-0308-scatterbug-not-caught-038-360p", "bright90");
  ]

(* One case per shifted frame: [read] on it gives what [read] gives on the
   frame itself; with [misses], the known misses are left out. *)
let shifted_cases ?(misses = false) read =
  List.filter_map
    (fun (path, probes) : Table_test.case option ->
      let shift, name = shift_and_frame path in
      if misses && List.mem (name, shift) known_misses then None
      else
        Some
          {
            name = Printf.sprintf "%s, %s: reads as unshifted" name shift;
            input = (fun () -> read (measurements probes));
            expectation = read (frame name);
          })
    shifted

(* fixtures/<folder>.shifted.second.probes.jsonl: a shifted frame's second
   read, by its shift and frame name. *)
let shifted_seconds = fixtures ".shifted.second"

let shifted_second shift name =
  Option.map
    (fun (_, probes) -> measurements probes)
    (List.find_opt
       (fun (path, _) -> shift_and_frame path = (shift, name))
       shifted_seconds)

(* A shifted frame by its shift and frame name. *)
let shifted_frame shift name =
  match
    List.find_opt
      (fun (path, _) -> shift_and_frame path = (shift, name))
      shifted
  with
  | Some (_, probes) -> measurements probes
  | None -> failwith ("no frame " ^ shift ^ "/" ^ name)

let yes_no b = if b then "yes" else "no"

let scene_shifted theme =
  Image_probe_fixtures.read_image_probes
    (Printf.sprintf "fixtures/%s.shifted.probes.jsonl" theme)

let scene_theme_case ~theme ~expected ~check : Table_test.case =
  {
    name = Printf.sprintf "scenes/%s theme expectations" theme;
    input =
      (fun () ->
        match
          Reader_test_scenes.check_theme ~theme ~frames:scenes ~expected ~check
        with
        | Ok () -> "ok"
        | Error errs ->
            String.concat "\n"
              (List.map Reader_test_scenes.format_theme_error errs));
    expectation = "ok";
  }

let scene_cross_theme_case ~theme ?allowlist ~read () : Table_test.case =
  {
    name = Printf.sprintf "scenes/%s cross-theme negatives" theme;
    input =
      (fun () ->
        match
          Reader_test_scenes.check_cross_theme ~theme ~frames:scenes ?allowlist
            ~read ()
        with
        | Ok () -> "ok"
        | Error errs ->
            String.concat "\n"
              (List.map Reader_test_scenes.format_cross_theme_error errs));
    expectation = "ok";
  }

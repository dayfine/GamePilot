open Frlg_readers
module Steps = Box_census_steps

type count = {
  species : string;
  total : int;
  shiny : int;
  unchecked : int;
  boxes : int list;
}

let nothing : Pc_box_walk.look =
  {
    view = { screen = Other; cursor = None };
    label = None;
    species = None;
    panel_empty = None;
    holds_item = None;
  }

let summary_shown m : Steps.summary =
  {
    species = Party_species.read_shown ();
    level = Member_level.read_shown ();
    shiny = Shiny_star.shiny m;
  }

let mon_menu_rows =
  [ "MOVE"; "SUMMARY"; "WITHDRAW"; "MARK"; "RELEASE"; "CANCEL" ]

(* The text lines are named by WITHDRAW's menu, a row lower. *)
let menu_label row =
  match
    Frlg_text.Line_reading.read (Text_data.glyphs ())
      (Frlg_text.Text_lines.pc_withdraw_menu_row (row - 1))
      mon_menu_rows
  with
  | Ok (Read { text; _ }) -> Some text
  | Ok (No_match _) | Error _ -> None

let menu_shown m : Steps.menu option =
  Option.map
    (fun row : Steps.menu -> { row; label = menu_label row })
    (Pc_move_menu.cursor m)

let on_summary m : Steps.look =
  { box = nothing; grid = None; menu = None; summary = Some (summary_shown m) }

let on_pc m : Steps.look =
  {
    box = Pc_box_look.look ();
    grid = Option.bind m Pc_box_occupancy.occupied;
    menu = Option.bind m menu_shown;
    summary = None;
  }

let look () =
  match Effects.read () with
  | Some m when Summary_screen.page m <> None -> on_summary m
  | m -> on_pc m

(* The grid as rows of six, 1 for a slot holding a Pokémon. *)
let grid_text g =
  let marks = List.map (fun o -> if o then '1' else '0') g in
  String.concat "-"
    (List.init 5 (fun row ->
         String.of_seq
           (List.to_seq (List.filteri (fun p _ -> p / 6 = row) marks))))

let summary_text (s : Steps.summary) =
  Printf.sprintf "summary (%s%s)"
    (Option.value ~default:"unread" s.species)
    (if s.shiny then ", shiny" else "")

let menu_text ({ row; label } : Steps.menu) =
  Printf.sprintf ", menu row %d (%s)" (row + 1)
    (Option.value ~default:"unread" label)

let describe ~surveying (l : Steps.look) =
  let shown () = Pc_box_look.describe l.box in
  match (l.summary, l.grid) with
  | Some s, _ -> summary_text s
  | None, Some g when surveying -> shown () ^ ", slots " ^ grid_text g
  | None, _ -> shown () ^ Option.fold ~none:"" ~some:menu_text l.menu

let read_title candidates =
  match Frlg_text.Box_title.read (Text_data.glyphs ()) candidates with
  | Ok (Read { text; _ }) -> Some text
  | Ok (No_match _) | Error _ -> None

let log_box_obs ~log b stars dist title path =
  let dist_s = Option.fold ~none:"?" ~some:(Printf.sprintf "%.1f") dist in
  let title_s = Option.value ~default:"none" title in
  let path_s = Option.fold ~none:"" ~some:(fun p -> " (" ^ p ^ ")") path in
  log
    (Printf.sprintf "Census: walked box %d: stars=%b (d=%s), title=%s%s."
       (b + 1) stars dist_s title_s path_s)

let already_seen seen b =
  List.exists (fun (o : Box_numbering.box_obs) -> o.walked = b) seen

let record_box ~log ~candidates b =
  let path = Effects.keep_run_frame (Printf.sprintf "box-%d" (b + 1)) in
  let m = Effects.read () in
  let stars =
    Option.bind m Box_wallpaper.stars |> Option.value ~default:false
  in
  let dist = Option.bind m Box_wallpaper.stars_distance in
  let title = read_title candidates in
  log_box_obs ~log b stars dist title path;
  { Box_numbering.walked = b; stars; title }

(* Observe a walked box's wallpaper and title on its first settled box screen
   (the hand on slot 0 or above the title bar, clear of both). *)
let observe_box ~log ~candidates seen steps (l : Steps.look) =
  match Steps.box steps with
  | Some b when Pc_box_walk.on_box_screen l.box && not (already_seen seen b) ->
      record_box ~log ~candidates b :: seen
  | _ -> seen

let rec run ~log ~candidates seen steps used =
  if used >= Steps.max_looks steps then
    Menu_input.fail "box_census" "not back on the overworld in time"
  else
    let l = look () in
    let seen = observe_box ~log ~candidates seen steps l in
    let steps, p = Steps.next steps l in
    log
      (Printf.sprintf "Census: %s: %s."
         (describe ~surveying:(Steps.surveying steps) l)
         (Pc_deposit_steps.press_to_string p));
    match p with
    | Done -> (Steps.entries steps, List.rev seen)
    | Fail why -> Menu_input.fail "box_census" why
    | p ->
        Pc_deposit.press p;
        run ~log ~candidates seen steps (used + 1)

let boxes ~log ~check ~candidates =
  Effects.with_probes
    (Pc_screen.probes @ Pc_move_menu.probes @ Pc_box_screen.probes
   @ Pc_box_occupancy.probes
    @ [ Box_wallpaper.border_probe ]
    @ Summary_screen.probes @ Shiny_star.probes)
    (fun () -> run ~log ~candidates [] (Steps.start ~check) 0)

(* A party member: [box] and [walked] -1, its slot/position from 0. *)
let party_box = -1

let member slot : Steps.entry =
  let species = Summary_paging.settled Party_species.read_shown in
  let level = Member_level.read_shown () in
  let shiny = Option.map Shiny_star.shiny (Effects.read ()) in
  {
    box = party_box;
    walked = party_box;
    slot = slot - 1;
    position = slot - 1;
    species;
    level;
    shiny;
  }

let party ~log =
  Effects.with_probes Shiny_star.probes (fun () ->
      Summary_paging.each_member ~label:"census party" ~log member)

let box_name ~absolute b =
  if b = party_box then "party"
  else if absolute then "Box " ^ string_of_int b
  else "walked box " ^ string_of_int (b + 1)

let entry_text ~absolute (e : Steps.entry) =
  let where =
    if e.box = party_box then Printf.sprintf "party %d" (e.slot + 1)
    else if absolute then Printf.sprintf "Box %d pos %d" e.box (e.position + 1)
    else Printf.sprintf "walked box %d %d" (e.walked + 1) (e.slot + 1)
  in
  Printf.sprintf "%s: %s%s" where
    (Option.value ~default:"unread" e.species)
    (match e.shiny with
    | Some true -> " (shiny)"
    | Some false -> " (not shiny)"
    | None -> "")

let count_of entries species =
  let mine =
    List.filter (fun (e : Steps.entry) -> e.species = Some species) entries
  in
  let where =
    List.sort_uniq compare (List.map (fun (e : Steps.entry) -> e.box) mine)
  in
  {
    species;
    total = List.length mine;
    shiny =
      List.length
        (List.filter (fun (e : Steps.entry) -> e.shiny = Some true) mine);
    unchecked =
      List.length (List.filter (fun (e : Steps.entry) -> e.shiny = None) mine);
    boxes = where;
  }

let counts entries =
  List.filter_map (fun (e : Steps.entry) -> e.species) entries
  |> List.sort_uniq compare
  |> List.map (count_of entries)

let shiny_text c =
  let unread =
    if c.unchecked > 0 then Printf.sprintf ", %d not read" c.unchecked else ""
  in
  if c.unchecked = c.total then "shiny not read"
  else Printf.sprintf "%d shiny%s" c.shiny unread

let count_text ~absolute c =
  Printf.sprintf "%s: %d (%s), in %s" c.species c.total (shiny_text c)
    (String.concat ", " (List.map (box_name ~absolute) c.boxes))

let log_summary ~log ~absolute entries =
  List.iter (fun e -> log ("Census: " ^ entry_text ~absolute e ^ ".")) entries;
  List.iter
    (fun c -> log ("Census count: " ^ count_text ~absolute c ^ "."))
    (counts entries);
  (match Census_ledger.unread entries with
  | 0 -> ()
  | n -> log ("Census count: " ^ Census_ledger.unread_text n ^ "."));
  let in_party =
    List.length
      (List.filter (fun (e : Steps.entry) -> e.box = party_box) entries)
  in
  log
    (Printf.sprintf "Census: %d Pokemon (%d in the party)."
       (List.length entries) in_party)

let apply_abs abs_of (e : Steps.entry) =
  if e.box = party_box then e else { e with box = abs_of e.walked }

let load_presets () =
  match Ace_presets.load () with
  | Ok p -> p
  | Error msg -> Menu_input.fail "box_census" msg

let census ~log ~check =
  let presets = load_presets () in
  let candidates = Box_numbering.candidates presets in
  let party_entries = party ~log in
  let box_entries, obs = boxes ~log ~check ~candidates in
  let raw = party_entries @ box_entries in
  match Box_numbering.resolve presets obs with
  | Ok abs_of ->
      let resolved = List.map (apply_abs abs_of) raw in
      log_summary ~log ~absolute:true resolved;
      resolved
  | Error (cause, msg) ->
      log_summary ~log ~absolute:false raw;
      Menu_input.fail cause msg

(* The ledger's lines against the census, then each Pokémon as a line the
   series reads back from the run's log (Census_ledger.entries_of_log). *)
let report ~log lines entries =
  List.iter
    (fun h -> log ("Census have: " ^ Census_ledger.have_text h ^ "."))
    (Census_ledger.tally lines entries);
  List.iter (fun e -> log (Census_ledger.entry_line e)) entries

let bad_check =
  Error
    (Pokemon_engine.Failure.cause ~repeats:true "bad_args"
       "box_census's \"shiny_check\" is \"all\" or a list of species")

let string_of = function `String s -> Some s | _ -> None

let names_check l =
  let names = List.filter_map string_of l in
  if List.length names = List.length l then Ok (fun s -> List.mem s names)
  else bad_check

let check_of_args (fields : Json_field.obj) =
  match List.assoc_opt "shiny_check" fields with
  | None -> Ok (fun _ -> false)
  | Some (`String "all") -> Ok (fun _ -> true)
  | Some (`List l) -> names_check l
  | Some _ -> bad_check

let lines_of args =
  Result.map_error
    (Pokemon_engine.Failure.cause ~repeats:true "bad_args")
    (Census_ledger.lines_of_args ~where:"box_census: " args)

let box_census ~log (_ : Pokemon_engine.Plan.event) args =
  let ( let* ) = Result.bind in
  let* asked = check_of_args args in
  let* lines = lines_of args in
  let check s = asked s || Census_ledger.checks lines s in
  Menu_input.run (fun () -> report ~log lines (census ~log ~check))

let handlers ~log = [ ("box_census", box_census ~log) ]

(* The cross-reader negatives check: each of a game's readers, run on the whole
   frames among the other readers' test images, must read nothing but where the
   frame truly shows its target. A game adopts it with a table of its readers,
   one fixture of the frames probed with every reader's probes (images named
   <folder>/<file>), its true overlaps, its known defects and the readers a
   program reads in one scene only. *)
open OUnit2

type reader = {
  name : string;
  own : string list; (* the image folders the reader's own tests cover *)
  reads : Wire.frame -> string option; (* [None]: it reads nothing *)
}

(* Images of one folder, by file name without its extension. *)
type images = All | Only of string list | All_but of string list

(* Frames that truly show the reader's target, and what they show. *)
type overlap = {
  reader : string;
  folder : string;
  images : images;
  shows : string;
}

(* A reader that reads its target where it is not: why, and how many frames of
   each folder it misreads. *)
type defect = { reader : string; cause : string; wrong : (string * int) list }

(* A reader a program reads in one scene only: its readings on other frames are
   printed but not held to the bar. Where it is read, and why that is enough. *)
type one_scene = { reader : string; read_in : string; reason : string }

type lists = {
  true_overlaps : overlap list;
  known_defects : defect list;
  one_scene_readers : one_scene list;
}

(* The share of its foreign frames a reader may misread. *)
let max_wrong_share = 0.01

let each_id_once (probes : Wire.probe_spec list) =
  let seen = Hashtbl.create 64 in
  List.filter
    (fun (p : Wire.probe_spec) ->
      let fresh = not (Hashtbl.mem seen p.id) in
      Hashtbl.replace seen p.id ();
      fresh)
    probes

let folder image = Filename.dirname image
let file image = Filename.remove_extension (Filename.basename image)

type outcome = {
  foreign : int; (* sampled frames outside the reader's own folders *)
  overlaps : int; (* readings listed as true *)
  stale : string list; (* listed as true, but nothing is read there *)
  wrong : (string * string) list; (* frame, reading: every other reading *)
}

let listed (o : overlap) image =
  folder image = o.folder
  &&
  match o.images with
  | All -> true
  | Only names -> List.mem (file image) names
  | All_but names -> not (List.mem (file image) names)

(* The frames an entry names that the reader does not read, and the entry
   itself when it names none. *)
let stale_of (o : overlap) foreign read =
  let named = List.filter (listed o) foreign in
  let unread = List.filter (fun image -> not (List.mem image read)) named in
  if named = [] then [ o.folder ^ ": no such frame" ] else unread

let outcome lists sample (r : reader) =
  let foreign =
    List.filter (fun (image, _) -> not (List.mem (folder image) r.own)) sample
  in
  let readings =
    List.filter_map
      (fun (image, probes) ->
        Option.map
          (fun reading -> (image, reading))
          (r.reads { seq = 1; t_ms = 0.; probes }))
      foreign
  in
  let mine =
    List.filter (fun (o : overlap) -> o.reader = r.name) lists.true_overlaps
  in
  let is_true (image, _) = List.exists (fun o -> listed o image) mine in
  let overlaps, wrong = List.partition is_true readings in
  {
    foreign = List.length foreign;
    overlaps = List.length overlaps;
    stale =
      List.concat_map
        (fun o -> stale_of o (List.map fst foreign) (List.map fst readings))
        mine;
    wrong;
  }

let share o =
  let must_be_nothing = o.foreign - o.overlaps in
  if must_be_nothing = 0 then 0.
  else float_of_int (List.length o.wrong) /. float_of_int must_be_nothing

let over o = share o > max_wrong_share

(* How many wrong readings each folder holds, folders in order. *)
let wrong_by_folder o =
  let folders =
    List.sort_uniq compare (List.map (fun (i, _) -> folder i) o.wrong)
  in
  List.map
    (fun f ->
      (f, List.length (List.filter (fun (i, _) -> folder i = f) o.wrong)))
    folders

let defect_of lists (r : reader) =
  List.find_opt (fun (d : defect) -> d.reader = r.name) lists.known_defects

let one_scene_of lists (r : reader) =
  List.find_opt
    (fun (a : one_scene) -> a.reader = r.name)
    lists.one_scene_readers

(* Over the bar, and held to it. *)
let fails lists sample (r : reader) =
  one_scene_of lists r = None && over (outcome lists sample r)

let counts_text counts =
  String.concat ", "
    (List.map (fun (f, n) -> Printf.sprintf "%s %d" f n) counts)

let print_outcome lists sample (r : reader) =
  let o = outcome lists sample r in
  Printf.printf "%-27s %3d foreign %3d overlap %3d wrong %5.1f%%%s\n" r.name
    o.foreign o.overlaps (List.length o.wrong)
    (100. *. share o)
    (match (one_scene_of lists r, over o) with
    | Some _, _ -> "  not held to the bar"
    | None, true -> "  OVER THE BAR"
    | None, false -> "");
  Option.iter
    (fun (a : one_scene) ->
      Printf.printf "  ONE SCENE ONLY %s: read in %s; %s (%s)\n" r.name
        a.read_in a.reason
        (counts_text (wrong_by_folder o)))
    (one_scene_of lists r);
  Option.iter
    (fun (d : defect) ->
      Printf.printf "  KNOWN DEFECT %s: %s (%s)\n" r.name d.cause
        (counts_text d.wrong))
    (defect_of lists r)

let lines = String.concat "\n"

(* Every wrong reading is counted in the reader's known defect, unless the
   reader is read in one scene only, and every frame listed as a true overlap
   is still read. *)
let reader_case lists sample (r : reader) =
  r.name >:: fun _ ->
  let o = outcome lists sample r in
  let known =
    match defect_of lists r with
    | Some d -> List.sort compare d.wrong
    | None -> []
  in
  assert_equal ~printer:lines
    ~msg:(r.name ^ " no longer reads these true overlaps: drop them")
    [] o.stale;
  assert_bool
    (Printf.sprintf
       "%s reads wrongly on: %s; its known defect lists: %s. Each reading:\n%s"
       r.name
       (counts_text (wrong_by_folder o))
       (counts_text known)
       (lines (List.map (fun (i, reading) -> i ^ ": " ^ reading) o.wrong)))
    (one_scene_of lists r <> None || wrong_by_folder o = known)

(* The lists name only readers of the table, and none both as a known defect
   and as read in one scene only. *)
let lists_case readers lists =
  "lists" >:: fun _ ->
  let names = List.map (fun (r : reader) -> r.name) readers in
  let listed =
    List.map (fun (o : overlap) -> o.reader) lists.true_overlaps
    @ List.map (fun (d : defect) -> d.reader) lists.known_defects
    @ List.map (fun (a : one_scene) -> a.reader) lists.one_scene_readers
  in
  assert_equal ~printer:lines ~msg:"listed readers not in the table" []
    (List.filter (fun n -> not (List.mem n names)) listed);
  assert_equal ~printer:lines
    ~msg:"read in one scene only, so not a known defect: drop one entry" []
    (List.filter_map
       (fun (r : reader) ->
         match (one_scene_of lists r, defect_of lists r) with
         | Some _, Some _ -> Some r.name
         | _ -> None)
       readers)

let suite name ~readers ~sample lists =
  Printf.printf "%s: %d readers on %d frames, at most %.0f%% wrong each\n" name
    (List.length readers) (List.length sample) (100. *. max_wrong_share);
  List.iter (print_outcome lists sample) readers;
  let names = List.map (fun (r : reader) -> r.name) in
  let allowed = List.filter (fun r -> one_scene_of lists r <> None) readers in
  let failing = List.filter (fails lists sample) readers in
  let held = List.length readers - List.length allowed in
  Printf.printf
    "%d of %d readers held to the bar are within it; over it: %s; read in one \
     scene only, not held to it: %s\n"
    (held - List.length failing)
    held
    (String.concat ", " (names failing))
    (String.concat ", " (names allowed));
  name
  >::: lists_case readers lists :: List.map (reader_case lists sample) readers

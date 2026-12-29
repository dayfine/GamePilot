(* Harvests icon templates from probe_images output over HOME box captures
   (write_icon_probe_spec.exe's probes, one capture per box, the box number
   read by its counter) and reads every slot of the dex-sync layout's boxes
   against them: a cross-frame check of Icon_match on another copy of each
   species.

     icon_cross_frame.exe PROBES.jsonl LAYOUT.json TEMPLATES_OUT [SHIFTED.jsonl]

   Captures from before December 29, 2026, when the living dex began at box 1:
   its odd boxes (1-69) give the templates. The layout (placed from box 261;
   the one the captures were filled by) names each filled slot's species in its boxes: each such slot prints a
   line when it does not read as that species, then the totals, the lowest
   scores and margins of the right reads and the highest of the wrong ones.
   Then every slot of boxes 296-300, read against the odd boxes' and the
   layout boxes' templates (a copy in the wrong slot left out,
   Icon_match.unless_misplaced), which TEMPLATES_OUT keeps (Icon_templates
   lines). With SHIFTED (the same captures with their colours
   shifted, named <shift>/<image>), each shifted slot whose reading differs
   from its capture's prints a line. *)

open Pokemon_home

let layout_start = 261
let spare_boxes = [ 296; 297; 298; 299; 300 ]
let last_living_box = 69
let frame probes : Wire.frame = { seq = 1; t_ms = 0.; probes }

let ok_or_exit what = function
  | Ok v -> v
  | Error e ->
      prerr_endline (what ^ ": " ^ e);
      exit 1

let boxes images =
  List.filter_map
    (fun (image, probes) ->
      let m = frame probes in
      Option.map (fun box -> (box, (image, m))) (Box_view.number m))
    images

let layout_species path =
  let json = ok_or_exit path (Repo_io.Json_file.read path) in
  let layout = ok_or_exit path (Home_dex_format.Dex_boxes_decode.layout json) in
  let selection =
    ok_or_exit "layout"
      (Home_dex_plan.Dex_layout.select layout ~start:layout_start
         ~milestone:"all")
  in
  List.map
    (fun (t : Home_dex_plan.Dex_layout.target) ->
      ((t.place.box, t.place.slot), t.national))
    selection.all_targets

(* The captured runs are from when the living dex began at box 1. *)
let living_dex_species ~box ~slot =
  Icon_templates.living_dex_species
    ~box:(box + Icon_templates.first_living_box - 1)
    ~slot

let living_templates frames =
  List.concat_map
    (fun (box, (_, m)) ->
      if box <= last_living_box then
        Icon_templates.harvest ~box
          ~species:(fun slot -> living_dex_species ~box ~slot)
          m
      else [])
    frames

let layout_templates living frames species =
  List.concat_map
    (fun (box, (_, m)) ->
      Icon_templates.harvest ~box
        ~species:
          (Icon_match.unless_misplaced living m (fun slot ->
               List.assoc_opt (box, slot) species))
        m)
    frames

let write_file path text =
  Out_channel.with_open_bin path (fun oc -> output_string oc text)

type outcome = { right : Icon_match.guess list; wrong : Icon_match.guess list }

let check_slot matcher m (box, slot) expected acc =
  let s = Icon_templates.slot_of_number slot in
  match Box_view.empty m s with
  | true -> acc
  | false -> (
      match Option.bind (Box_icon.window m s) (Icon_match.guess matcher) with
      | Some g when g.national_dex = expected ->
          { acc with right = g :: acc.right }
      | Some g ->
          Printf.printf "box %d slot %d: layout #%04d, read %s\n" box slot
            expected
            (Icon_match.reading_to_string (Icon_match.decide (Some g)));
          { acc with wrong = g :: acc.wrong }
      | None -> acc)

let lowest n key gs =
  List.filteri (fun i _ -> i < n) (List.sort Float.compare (List.map key gs))

let highest n key gs =
  List.rev (lowest (List.length gs) key gs) |> List.filteri (fun i _ -> i < n)

let floats l = String.concat " " (List.map (Printf.sprintf "%.3f") l)
let count p l = List.length (List.filter p l)

let species g =
  match Icon_match.decide (Some g) with Species _ -> true | _ -> false

let report o =
  Printf.printf "right %d (as species %d), wrong %d (as species %d)\n"
    (List.length o.right) (count species o.right) (List.length o.wrong)
    (count species o.wrong);
  Printf.printf "right, lowest scores: %s\n"
    (floats (lowest 8 (fun (g : Icon_match.guess) -> g.score) o.right));
  Printf.printf "right, lowest margins: %s\n"
    (floats (lowest 8 (fun (g : Icon_match.guess) -> g.margin) o.right));
  Printf.printf "wrong, highest scores: %s\n"
    (floats (highest 8 (fun (g : Icon_match.guess) -> g.score) o.wrong));
  Printf.printf "wrong, highest margins: %s\n"
    (floats (highest 8 (fun (g : Icon_match.guess) -> g.margin) o.wrong))

let read_box matcher (box, (_, m)) =
  Printf.printf "box %d:\n" box;
  List.iteri
    (fun i s ->
      Printf.printf "  slot %d: %s\n" (i + 1)
        (Icon_match.reading_to_string (Icon_match.read matcher m s)))
    (Box_view.all_slots Home_box)

let compare_shifted matcher frames shifted =
  let differ = ref 0 in
  List.iter
    (fun (image, probes) ->
      let base = Image_probe_fixtures.unshifted image in
      match List.find_opt (fun (_, (i, _)) -> i = base) frames with
      | None -> ()
      | Some (_, (_, m)) ->
          List.iter
            (fun s ->
              let a = Icon_match.read matcher m s
              and b = Icon_match.read matcher (frame probes) s in
              let label r =
                match r with
                | Icon_match.Species g -> Printf.sprintf "#%04d" g.national_dex
                | Unknown _ -> "unknown"
                | Empty -> "empty"
              in
              if label a <> label b then (
                incr differ;
                Printf.printf "%s %s: %s, shifted %s\n" image
                  (Box_view.slot_to_string s)
                  (label a) (label b)))
            (Box_view.all_slots Home_box))
    shifted;
  Printf.printf "shifted readings that differ: %d\n" !differ

let () =
  match Array.to_list Sys.argv with
  | _ :: probes :: layout :: out :: rest ->
      let frames = boxes (Image_probe_fixtures.read_image_probes probes) in
      let species = layout_species layout in
      let living = living_templates frames in
      Printf.printf "templates: %d\n" (List.length living);
      let matcher = Icon_match.prepare living in
      let o =
        List.fold_left
          (fun acc (((box, _) as place), expected) ->
            match List.assoc_opt box frames with
            | Some (_, m) -> check_slot matcher m place expected acc
            | None -> acc)
          { right = []; wrong = [] } species
      in
      report o;
      let extra = layout_templates matcher frames species in
      Printf.printf "layout templates: %d\n" (List.length extra);
      write_file out (Icon_templates.to_lines (living @ extra));
      let all = Icon_match.prepare (living @ extra) in
      List.iter
        (fun box ->
          Option.iter
            (fun f -> read_box all (box, f))
            (List.assoc_opt box frames))
        spare_boxes;
      List.iter
        (fun path ->
          compare_shifted matcher frames
            (Image_probe_fixtures.read_image_probes path))
        rest
  | _ ->
      prerr_endline
        "usage: icon_cross_frame.exe PROBES.jsonl LAYOUT.json TEMPLATES_OUT \
         [SHIFTED.jsonl]";
      exit 2

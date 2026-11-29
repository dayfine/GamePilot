(* The foe status badge reader (Battle_hud.foe_status) on native mGBA frames:
   Route 10's wild battles at the action menu (dex-route10/, a healthy Ekans
   and Voltorb and a caught Spearow), and the same frames with a status badge
   drawn on the foe's HP box as the game draws it (status-badge/, by
   dev/reader_fixtures/frlg_status_badge.py from pret pokefirered's tiles and
   status colours): PAR and SLP on all three, PSN, FRZ and BRN on Ekans. The
   fixtures are probe_images output (regen_fixtures.sh status, from
   status.mgba.map); each image's name carries its status after "__".

   The shifted fixture holds every frame at brightness x0.9 and x1.1, each
   channel +-12 and 10% toward mid-grey (dev/reader_fixtures/shift_frame.py):
   a PAR frame must still read Paralyzed and no other frame may. The headroom
   case holds the worst PAR reading across them against Battle_hud's
   thresholds (chroma 60 at least, blue share 0.27 at most, red and green
   shares 0.04 apart at most).

   NOTE: at brightness x0.9 Battle_screen.foe_box itself fails (the box's
   light edges sum 660, its floor is 680), so no status is read there; the
   headroom case still counts those frames' badge.

   NOTE: shifted, the SLP badge and a caught species' healthy box are not
   told apart (the reader tells them by brightness alone), so the shifted
   cases check paralysis only.

   TODO(test): a console capture of a paralysed foe (Switch, console B's
   Stun Spore Parasect) and of a real mGBA one, beside the drawn badges. *)

open Frlg_readers

let measurements probes : Effects.measurements = { seq = 0; t_ms = 0.; probes }

let tag image =
  let base = Filename.remove_extension (Filename.basename image) in
  match String.split_on_char '_' base |> List.rev with
  | last :: "" :: _ -> last
  | _ -> failwith ("no tag in " ^ image)

let status_name = function
  | Battle_hud.Healthy -> "healthy"
  | Asleep -> "slp"
  | Paralyzed -> "par"
  | Other_status -> "other"

let expected_status image =
  match tag image with "psn" | "frz" | "brn" -> "other" | t -> t

let read probes =
  match Battle_hud.foe_status (measurements probes) with
  | Some status -> status_name status
  | None -> "no reading"

let paralysed probes =
  let m = measurements probes in
  if not (Battle_screen.foe_box m) then "no foe box"
  else
    match Battle_hud.foe_status m with
    | Some Battle_hud.Paralyzed -> "paralysed"
    | Some _ | None -> "not paralysed"

let shift image =
  match String.split_on_char '/' image with
  | "." :: s :: _ | s :: _ -> s
  | [] -> ""

let real = Wire.read_image_probes "fixtures/status.mgba.probes.jsonl"
let shifted = Wire.read_image_probes "fixtures/status.mgba.shifted.probes.jsonl"

let real_cases =
  List.map
    (fun (image, probes) : Table_test.case ->
      {
        name = "mgba: " ^ image;
        input = (fun () -> read probes);
        expectation = expected_status image;
      })
    real

let shifted_cases =
  List.map
    (fun (image, probes) : Table_test.case ->
      {
        name = "mgba shifted: " ^ image;
        input = (fun () -> paralysed probes);
        expectation =
          (if shift image = "bright90" then "no foe box"
           else if tag image = "par" then "paralysed"
           else "not paralysed");
      })
    shifted

let badge_mean probes =
  match List.assoc_opt "battle.hud.foe_status" probes with
  | Some (Wire.Color_stats { mean; _ }) -> mean
  | _ -> failwith "no foe status probe"

(* Chroma, blue share and red-green gap of one PAR frame's badge probe. *)
let par_margins probes =
  let ({ r; g; b } : Wire.rgb) = badge_mean probes in
  let sum = r +. g +. b in
  let chroma = Float.max r (Float.max g b) -. Float.min r (Float.min g b) in
  (chroma, b /. sum, Float.abs (r -. g) /. sum)

let worst_par () =
  let margins =
    List.filter (fun (image, _) -> tag image = "par") (real @ shifted)
    |> List.map (fun (_, probes) -> par_margins probes)
  in
  let chroma = List.fold_left (fun m (c, _, _) -> Float.min m c) 255. margins in
  let blue = List.fold_left (fun m (_, b, _) -> Float.max m b) 0. margins in
  let gap = List.fold_left (fun m (_, _, d) -> Float.max m d) 0. margins in
  Printf.sprintf "%d frames: chroma %.1f, blue %.3f, red-green gap %.3f"
    (List.length margins) chroma blue gap

let () =
  Table_test.run "status readers"
    (real_cases @ shifted_cases
    @ [
        {
          name = "PAR headroom";
          input = worst_par;
          expectation =
            "30 frames: chroma 80.6, blue 0.243, red-green gap 0.021";
        };
      ])

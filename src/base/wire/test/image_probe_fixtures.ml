(* Test fixtures: reading probe JSONL files and building shifted-color cases. *)

let read_image_probes path =
  match Wire.read_image_probes path with
  | Ok images -> images
  | Error e -> failwith (path ^ ": " ^ e)

(* Strip the leading shift directory from a shifted capture's path
   ("./<shift>/<file>" -> "./<file>", or "<shift>/<file>" -> "<file>"). *)
let unshifted image =
  match String.split_on_char '/' image with
  | "." :: _ :: (_ :: _ as rest) -> "./" ^ String.concat "/" rest
  | shift :: (_ :: _ as rest) when shift <> "." && shift <> "" ->
      String.concat "/" rest
  | _ -> failwith ("no shift in " ^ image)

(* One [Table_test.case] per shifted capture: [read] on the shifted probes
   must match [read] on the unshifted capture in [fixtures], unless [override]
   gives a different expectation for that shifted path. *)
let shifted_cases ?(prefix = "shifted: ") ?override ~fixtures ~shifted read =
  List.map
    (fun (image, probes) : Table_test.case ->
      let expectation =
        match Option.bind override (fun f -> f image) with
        | Some expected -> expected
        | None -> read (List.assoc (unshifted image) fixtures)
      in
      { name = prefix ^ image; input = (fun () -> read probes); expectation })
    shifted

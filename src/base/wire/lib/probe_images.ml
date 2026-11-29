open Json_fields

type json = Yojson.Safe.t
type image_probes = string * (string * Probe_result.probe_result) list

(* [probes] first, as the tuple expression this replaces read it. *)
let image_probes_of_json j =
  let what = "probe_images line" in
  let* probes = field what "probes" j in
  let* probes = Probe_result.probes_of_json (what ^ ".probes") probes in
  let+ image = string_field what "image" j in
  (image, probes)

let image_probes_of_line line =
  let* j = parse_json line in
  image_probes_of_json j

let image_probes_of_string text =
  String.split_on_char '\n' text
  |> List.filter (fun line -> String.trim line <> "")
  |> map_list image_probes_of_line

let read_image_probes path =
  image_probes_of_string (In_channel.with_open_bin path In_channel.input_all)

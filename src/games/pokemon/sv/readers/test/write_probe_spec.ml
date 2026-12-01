(* Prints the [subscribe] params of SV's readers' probes on the native
   viewport, for the daemon's offline [probe_images] tool (regen_fixture.sh).
   Given [radar]: the minimap's N ({!Sv_readers.Radar_north}), its template
   named by its file, which the script copies beside the spec. *)

let native : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

let print probes =
  let request =
    Wire.json_of_message (Request { id = 1; call = Subscribe probes })
  in
  print_endline
    (Yojson.Safe.pretty_to_string (Yojson.Safe.Util.member "params" request))

let () =
  match Sys.argv with
  | [| _; "radar" |] ->
      print
        (Sv_readers.Radar_north.probes ~picture:native
           ~template:(Filename.basename Sv_readers.Radar_north.template))
  | _ -> prerr_endline "usage: write_probe_spec radar"

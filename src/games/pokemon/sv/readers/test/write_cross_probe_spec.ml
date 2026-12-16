(* Prints the [subscribe] params of every SV reader's probes
   (Sv_cross_readers.probes) on the native viewport, for probe_images over the
   cross-reader sample (regen_fixture.sh). ROOT is the repo's root, absolute:
   each template is named by its path there. *)
let () =
  match Sys.argv with
  | [| _; root |] ->
      let request =
        Wire.json_of_message
          (Request { id = 1; call = Subscribe (Sv_cross_readers.probes ~root) })
      in
      print_endline
        (Yojson.Safe.to_string (Yojson.Safe.Util.member "params" request))
  | _ -> prerr_endline "usage: write_cross_probe_spec ROOT"

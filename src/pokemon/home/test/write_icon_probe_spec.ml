(* Prints the [subscribe] params for the daemon's offline [probe_images] tool
   (regen_icon_fixture.sh): the box view's probes (the counter and each slot's
   empty test, the counter's templates named by the asset files beside the
   spec) and each slot's icon window (Box_icon). *)

open Pokemon_home

let templates : Box_view.templates =
  {
    slash = "box-counter-slash-300.png";
    digits = List.init 10 (fun d -> (d, Printf.sprintf "box-digit-%d.png" d));
  }

let () =
  let probes = Box_view.probes templates @ Box_icon.probes () in
  let request =
    Wire.json_of_message (Request { id = 1; call = Subscribe probes })
  in
  print_endline
    (Yojson.Safe.pretty_to_string (Yojson.Safe.Util.member "params" request))

(* Ctl_readers: the table gamepilot ctl read NAME looks a reader up in, and one
   reader run as ctl runs it, on real Switch captures (the readers' own
   fixtures, games/pokemon/frlg/readers/test/fixtures/switch.probes.jsonl).
   The fake handler stands in for the daemon: every subscription is granted
   and each read returns the one frame under test. *)

open OUnit2
open Matchers
module C = Frlg_ctl_readers.Ctl_readers

let fixtures = "../../readers/test/fixtures/switch.probes.jsonl"
let frames = lazy (Image_probe_fixtures.read_image_probes fixtures)

(* The probes of the fixture image with this name. *)
let frame image =
  match List.assoc_opt image (Lazy.force frames) with
  | Some probes -> probes
  | None -> failwith ("no fixture " ^ image)

(* [f], its reads answered by [frame] and its subscriptions granted. *)
let on_opt (frame : Effects.measurements option) f =
  Effect.Deep.match_with f ()
    {
      retc = Fun.id;
      exnc = raise;
      effc =
        (fun (type a) (eff : a Effect.t) ->
          match eff with
          | Effects.Read ->
              Some
                (fun (k : (a, _) Effect.Deep.continuation) ->
                  Effect.Deep.continue k frame)
          | Effects.Subscribe ps ->
              Some
                (fun (k : (a, _) Effect.Deep.continuation) ->
                  Effect.Deep.continue k
                    (List.map (fun (p : Wire.probe_spec) -> p.id) ps))
          | Effects.Unsubscribe ids ->
              Some
                (fun (k : (a, _) Effect.Deep.continuation) ->
                  Effect.Deep.continue k ids)
          | _ -> None);
    }

let on probes f =
  let m : Effects.measurements = { seq = 1; t_ms = 0.; probes } in
  on_opt (Some m) f

let whole_frame : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

let reader name =
  match List.find_opt (fun (r : C.reader) -> r.name = name) C.all with
  | Some r -> r
  | None -> failwith ("no reader " ^ name)

(* Reader [name]'s fields on fixture [image]. *)
let fields name image =
  on (frame image) (fun () -> (reader name).read ~picture:whole_frame)

let names = List.map (fun (r : C.reader) -> r.name) C.all
let text = equal_to ~printer:Fun.id
let arrow = "AdvanceWhiteDialogDetector/English-Bulba_True__dialog-arrow.png"
let corridor = "WhiteDialogDetector/SSAnne1F_Corridor_False__none.png"

(* Reader [name] on fixture [image] prints [key: value]. *)
let reads name image key value =
  name ^ " " ^ key ^ " on " ^ image >:: fun _ ->
  assert_that
    (List.assoc_opt key (fields name image))
    (is_some_and (text value))

let () =
  run_test_tt_main
    ("ctl_readers"
    >::: [
           ( "no two readers share a name" >:: fun _ ->
             assert_that
               (List.length (List.sort_uniq compare names))
               (equal_to ~printer:string_of_int (List.length names)) );
           ( "every reader says what it prints" >:: fun _ ->
             assert_that C.all
               (each (field (fun (r : C.reader) -> r.doc) (not_ (text "")))) );
           reads "dialog" arrow "text_box" "yes";
           reads "dialog" arrow "advance_arrow" "yes";
           reads "dialog" corridor "text_box" "no";
           ( "no frame from the daemon reports a frame field" >:: fun _ ->
             let got =
               on_opt None (fun () ->
                   (reader "dialog").read ~picture:whole_frame)
             in
             assert_that
               (List.assoc_opt "frame" got)
               (is_some_and (text "none from the daemon")) );
         ])

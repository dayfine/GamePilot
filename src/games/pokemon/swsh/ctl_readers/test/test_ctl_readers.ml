(* Ctl_readers: SwSh's table gamepilot ctl read looks a reader up in, its names
   beside another game's in the one table, and readers run as ctl runs them on
   Shield console B frames (the readers' own fixtures,
   games/pokemon/swsh/readers/test/fixtures). The fake handler stands in for
   the daemon: every subscription is granted and each read returns the one
   frame under test. *)

open OUnit2
open Matchers
module C = Swsh_ctl_readers.Ctl_readers

let fixtures = "../../readers/test/fixtures/"
let whole_frame : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

(* The probes of fixture [image] in [file]. *)
let frame file image =
  match
    List.assoc_opt image
      (Image_probe_fixtures.read_image_probes (fixtures ^ file))
  with
  | Some probes -> probes
  | None -> failwith ("no fixture " ^ image)

(* [f], its reads answered by [probes] and its subscriptions granted. *)
let on probes f =
  let m : Effects.measurements = { seq = 1; t_ms = 0.; probes } in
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
                  Effect.Deep.continue k (Some m))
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

(* SwSh's readers as gamepilot's checkpoint families name them, beside a
   stand-in for FireRed's [battle] (a game may not link another game's
   library). *)
let table =
  let frlg_battle : Ctl_script.reader =
    { name = "battle"; doc = "FireRed's"; read = (fun ~picture:_ -> []) }
  in
  Ctl_script.game_readers ~game:"frlg" [ frlg_battle ]
  @ Ctl_script.game_readers ~game:"swsh" C.all

let found name =
  match Ctl_script.find_reader table name with
  | Ok r -> r.name
  | Error e -> "error: " ^ e

let text = equal_to ~printer:Fun.id
let names = List.map (fun (r : C.reader) -> r.name) C.all
let table_names = List.map (fun (r : Ctl_script.reader) -> r.name) table

let resolves name =
  "swsh_" ^ name ^ " is SwSh's" >:: fun _ ->
  assert_that (found ("swsh_" ^ name)) (text ("swsh_" ^ name))

(* Reader [name] on fixture [image] of [file] prints [key: value]. *)
let reads name file image key value =
  name ^ " " ^ key ^ " on " ^ image >:: fun _ ->
  let r =
    match Ctl_script.find_reader table ("swsh_" ^ name) with
    | Ok r -> r
    | Error e -> failwith e
  in
  assert_that
    (List.assoc_opt key
       (on (frame file image) (fun () -> r.read ~picture:whole_frame)))
    (is_some_and (text value))

let scenes = "scenes.probes.jsonl"

let () =
  run_test_tt_main
    ("swsh ctl_readers"
    >::: List.map resolves names
         @ [
             ( "no two readers of either game share a name" >:: fun _ ->
               assert_that
                 (List.length (List.sort_uniq compare table_names))
                 (equal_to ~printer:string_of_int (List.length table_names)) );
             ( "every reader says what it prints" >:: fun _ ->
               assert_that C.all
                 (each (field (fun (r : C.reader) -> r.doc) (not_ (text ""))))
             );
             ( "battle is no game's reader, FireRed's only by its prefix"
             >:: fun _ ->
               assert_that (found "battle")
                 (text
                    "error: unknown reader battle; each reader names its game: \
                     frlg_battle") );
             ( "a SwSh name without its prefix is not found" >:: fun _ ->
               assert_that (found "battle_menu")
                 (text
                    "error: unknown reader battle_menu; each reader names its \
                     game: swsh_battle_menu") );
             reads "battle_menu" scenes "menus/battle-menu.jpg" "shown" "yes";
             reads "battle_menu" scenes "menus/battle-menu.jpg" "selected"
               "0 Fight";
             reads "battle_menu" scenes "menus/living-room.jpg" "shown" "no";
             reads "main_menu" scenes "menus/main-menu.jpg" "open" "yes";
             reads "main_menu" scenes "menus/living-room.jpg" "open" "no";
             reads "dialog" scenes "menus/white-dialog.jpg" "box" "white";
             reads "overworld" scenes "y_comm/free-route-5-bridge.jpg"
               "y_comm_icon" "yes";
             reads "overworld" scenes "y_comm/not-battle-menu.jpg" "y_comm_icon"
               "no";
             reads "area_banner" scenes "area_banner/bridge-field-1.jpg" "area"
               "Bridge Field";
             reads "area_banner" scenes "y_comm/not-battle-menu.jpg" "shown"
               "no";
           ])

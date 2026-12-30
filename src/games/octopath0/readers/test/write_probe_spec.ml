(* Prints the [subscribe] params of Octopath 0's readers on the native viewport,
   for the daemon's offline [probe_images] tool (regen_fixture.sh): with [scenes]
   every reader's but the cards' HP and SP; with [cards] the cards' names,
   padlock and numbers. *)

open Octopath0_readers

let native : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }
let names = Screen_template.file

let print probes =
  let request =
    Wire.json_of_message (Request { id = 1; call = Subscribe probes })
  in
  print_endline
    (Yojson.Safe.pretty_to_string (Yojson.Safe.Util.member "params" request))

let () =
  match Sys.argv with
  | [| _; "cards" |] ->
      print
        (Party_cards.name_probes ~picture:native
        @ Party_cards.player_probes ~names ~picture:native
        @ Party_cards.number_probes ~picture:native)
  | _ ->
      print
        (Battle_screen.probes ~names ~picture:native
        @ Ship_menu.probes ~names ~picture:native
        @ Ship_menu.item_probes ~picture:native
        @ Field_place.probes ~names ~picture:native
        @ Party_cards.name_probes ~picture:native
        @ Party_cards.player_probes ~names ~picture:native
        @ Party_cards.money_probe ~picture:native)

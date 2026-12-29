(* The party's cards on the ship's menu: names, HP, SP and money, against the
   numbers read by eye from the captures. *)

open Octopath0_readers

let card_text (place, (c : Party_cards.card)) =
  Printf.sprintf "%s %s %d/%d %d/%d"
    (Party_member.place_text place)
    (Party_member.name c.member)
    c.hp.now c.hp.most c.sp.now c.sp.most

let cards_text m =
  match Party_cards.cards m with
  | None -> "no cards"
  | Some cards -> String.concat "; " (List.map card_text cards)

let members_text m =
  match Party_cards.members m with
  | None -> "no members"
  | Some members ->
      String.concat " "
        (List.map (fun (_, who) -> Party_member.name who) members)

let money_text m =
  Option.fold ~none:"no money" ~some:string_of_int (Party_cards.money m)

let case images read name image expectation =
  let input () =
    match List.assoc_opt image images with
    | None -> "not in the fixture"
    | Some probes -> read { Wire.seq = 0; t_ms = 0.; probes }
  in
  { Table_test.name; input; expectation }

let cases images =
  let cards = case images cards_text
  and members = case images members_text
  and money = case images money_text in
  [
    cards "four hurt" "menu/main-four-hurt.jpg"
      "row 1 front 畢烏斯 634/2191 109/119; row 1 back 席亞莎 1905/1905 160/160; row \
       2 front Kosmos 1961/1961 111/112; row 2 back 海德妮 1822/1822 112/112; row \
       3 front 歐爾貝克 724/2350 77/80; row 3 back 克爾薩斯 1634/1634 98/98; row 4 \
       front 芬恩 0/1812 150/156; row 4 back 黛麗緹雅 691/1910 127/127";
    cards "one down, one revived" "menu/two-down.jpg"
      "row 1 front 畢烏斯 711/2191 80/119; row 1 back 席亞莎 1905/1905 136/160; row \
       2 front Kosmos 0/1961 101/112; row 2 back 海德妮 1822/1822 112/112; row 3 \
       front 歐爾貝克 1617/2350 80/80; row 3 back 克爾薩斯 1634/1634 98/98; row 4 \
       front 芬恩 1812/1812 147/156; row 4 back 黛麗緹雅 1910/1910 127/127";
    cards "the front healed" "menu/front-healed.jpg"
      "row 1 front 畢烏斯 2175/2191 56/119; row 1 back 席亞莎 1905/1905 112/160; row \
       2 front Kosmos 1961/1961 101/112; row 2 back 海德妮 1822/1822 112/112; row \
       3 front 歐爾貝克 2350/2350 80/80; row 3 back 克爾薩斯 1634/1634 98/98; row 4 \
       front 芬恩 1812/1812 147/156; row 4 back 黛麗緹雅 1910/1910 127/127";
    cards "a plum used from the bag" "menu/plum-used.jpg"
      "row 1 front 畢烏斯 2175/2191 96/119; row 1 back 席亞莎 1905/1905 112/160; row \
       2 front Kosmos 1961/1961 101/112; row 2 back 海德妮 1822/1822 112/112; row \
       3 front 歐爾貝克 2350/2350 80/80; row 3 back 克爾薩斯 1634/1634 98/98; row 4 \
       front 芬恩 1812/1812 147/156; row 4 back 黛麗緹雅 1910/1910 127/127";
    members "two members swapped" "menu/formation-swapped.jpg"
      "畢烏斯 席亞莎 黛麗緹雅 海德妮 歐爾貝克 克爾薩斯 芬恩 Kosmos";
    money "the money in the main menu" "menu/main-four-hurt.jpg" "248991";
    money "the money on the recovery page" "menu/front-healed.jpg" "298991";
    money "no money on the formation page" "menu/formation-swapped.jpg"
      "no money";
    money "no money at sea" "field/sea.jpg" "no money";
    cards "no cards at sea" "field/sea.jpg" "no cards";
  ]

let () =
  match Wire.read_image_probes "fixtures/cards.probes.jsonl" with
  | Error e ->
      Table_test.report "fixture" (Error e);
      Table_test.finish ()
  | Ok images -> Table_test.run "party_cards" (cases images)

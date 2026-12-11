let run steps ~leave ~attempts ~party =
  Result.map
    (fun line ->
      leave ();
      line ^ " Left the battle: the shiny roams on.")
    (Shiny_park.run steps ~attempts ~party)

let leave_battle ~log () =
  Effects.with_probes Frlg_readers.Screen_facts.probes (fun () ->
      Roamer_search.flee ~log)

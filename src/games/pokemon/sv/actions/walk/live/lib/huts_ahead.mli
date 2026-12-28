(** Which way a station's huts lie, from picture to picture of a run
    ({!Sv_readers.Station_huts}). Their panels are looked for near the grass's
    edge of the race before, as a race's probes are fixed when it begins. One
    reading is no proof: two in a row have to agree. GamePilot's own. *)

include Landmark_reader.S

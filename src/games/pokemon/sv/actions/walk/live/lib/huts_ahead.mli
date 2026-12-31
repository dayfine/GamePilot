(** Which way a station's huts lie, from picture to picture of a run
    ({!Sv_readers.Station_huts}). Their panels are looked for near the grass's
    edge of the race before, as a race's probes are fixed when it begins, and
    may stand on that edge, on their own picture's, or on grass past a near
    rock: the first is off when the camera has turned since, the second when
    half the lawn lies in shade. One reading is no proof: two in a row have to
    agree. GamePilot's own. *)

include Landmark_reader.S

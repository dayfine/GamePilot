include Boxed_landmark.Make (struct
  include Sv_readers.Lone_tree

  let read_by = "lone_tree"
end)

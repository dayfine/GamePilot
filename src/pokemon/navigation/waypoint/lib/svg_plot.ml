module M = Waypoint_map
module RC = Route_compiler

type layout = {
  padding : float;
  header_height : float;
  default_width : float;
  default_height : float;
  min_span : float;
  node_radius : float;
  label_dx : float;
  label_dy : float;
  route_label_dy : float;
  title_x : float;
  title_y : float;
  midpoint_factor : float;
  ms_per_sec : float;
  origin : float;
  initial_buffer_bytes : int;
  edge_stroke_width : float;
  route_stroke_width : float;
}

let layout =
  {
    padding = 60.0;
    header_height = 28.0;
    default_width = 240.0;
    default_height = 140.0;
    min_span = 40.0;
    node_radius = 6.0;
    label_dx = 10.0;
    label_dy = 4.0;
    route_label_dy = -6.0;
    title_x = 12.0;
    title_y = 20.0;
    midpoint_factor = 0.5;
    ms_per_sec = 1000.0;
    origin = 0.0;
    initial_buffer_bytes = 2048;
    edge_stroke_width = 2.0;
    route_stroke_width = 3.5;
  }

let escape_xml s =
  let buf = Buffer.create (String.length s) in
  String.iter
    (function
      | '&' -> Buffer.add_string buf "&amp;"
      | '<' -> Buffer.add_string buf "&lt;"
      | '>' -> Buffer.add_string buf "&gt;"
      | '"' -> Buffer.add_string buf "&quot;"
      | '\'' -> Buffer.add_string buf "&#39;"
      | c -> Buffer.add_char buf c)
    s;
  Buffer.contents buf

let expand_extent (lx, hx, ly, hy) (n : M.node) =
  ( Float.min lx n.pos.x,
    Float.max hx n.pos.x,
    Float.min ly n.pos.y,
    Float.max hy n.pos.y )

let bounds_of_nodes (nodes : M.node list) =
  match nodes with
  | [] ->
      (layout.origin, layout.origin, layout.default_width, layout.default_height)
  | first :: rest ->
      let init = (first.pos.x, first.pos.x, first.pos.y, first.pos.y) in
      let min_x, max_x, min_y, max_y = List.fold_left expand_extent init rest in
      let span_x = Float.max (max_x -. min_x) layout.min_span in
      let span_y = Float.max (max_y -. min_y) layout.min_span in
      let vx = min_x -. layout.padding in
      let vy = min_y -. layout.padding -. layout.header_height in
      let vw = span_x +. (layout.padding +. layout.padding) in
      let vh =
        span_y +. (layout.padding +. layout.padding) +. layout.header_height
      in
      (vx, vy, vw, vh)

let node_color = function
  | M.Spawn -> "#2b8a3e"
  | M.Door -> "#1971c2"
  | M.Corner -> "#495057"
  | M.Cutscene -> "#9c36b5"
  | M.Trainer -> "#e03131"
  | M.Landmark -> "#f08c00"

let add_defs buf =
  Buffer.add_string buf
    "  <defs>\n\
    \    <marker id=\"arrow-edge\" viewBox=\"0 0 10 10\" refX=\"9\" refY=\"5\" \
     markerWidth=\"6\" markerHeight=\"6\" orient=\"auto-start-reverse\">\n\
    \      <path d=\"M 0 1 L 10 5 L 0 9 z\" fill=\"#868e96\"/>\n\
    \    </marker>\n\
    \    <marker id=\"arrow-route\" viewBox=\"0 0 10 10\" refX=\"9\" \
     refY=\"5\" markerWidth=\"7\" markerHeight=\"7\" orient=\"auto\">\n\
    \      <path d=\"M 0 1 L 10 5 L 0 9 z\" fill=\"#d9480f\"/>\n\
    \    </marker>\n\
    \  </defs>\n"

let draw_edge buf (a : M.node) (b : M.node) (edge : M.edge) =
  let stroke = if edge.grass then "#2f9e44" else "#868e96" in
  let dash = if edge.grass then " stroke-dasharray=\"5,3\"" else "" in
  let marker =
    if edge.reversible then "" else " marker-end=\"url(#arrow-edge)\""
  in
  Printf.bprintf buf
    "  <line x1=\"%.1f\" y1=\"%.1f\" x2=\"%.1f\" y2=\"%.1f\" stroke=\"%s\" \
     stroke-width=\"%.1f\"%s%s/>\n"
    a.pos.x a.pos.y b.pos.x b.pos.y stroke layout.edge_stroke_width dash marker

let render_edge buf (map : M.t) (edge : M.edge) =
  match (M.find_node map edge.from_node, M.find_node map edge.to_node) with
  | Some a, Some b -> draw_edge buf a b edge
  | _ -> ()

let draw_route_leg buf (a : M.node) (b : M.node) (leg : RC.leg) =
  let mx = (a.pos.x +. b.pos.x) *. layout.midpoint_factor in
  let my =
    ((a.pos.y +. b.pos.y) *. layout.midpoint_factor) +. layout.route_label_dy
  in
  let sec = float_of_int leg.duration_ms /. layout.ms_per_sec in
  Printf.bprintf buf
    "  <line x1=\"%.1f\" y1=\"%.1f\" x2=\"%.1f\" y2=\"%.1f\" \
     stroke=\"#d9480f\" stroke-width=\"%.1f\" \
     marker-end=\"url(#arrow-route)\"/>\n"
    a.pos.x a.pos.y b.pos.x b.pos.y layout.route_stroke_width;
  Printf.bprintf buf
    "  <text x=\"%.1f\" y=\"%.1f\" font-family=\"monospace\" font-size=\"10\" \
     fill=\"#d9480f\" text-anchor=\"middle\">%.0f° %.2fs</text>\n"
    mx my leg.heading_deg sec

let render_route_leg buf (map : M.t) (leg : RC.leg) =
  match (M.find_node map leg.from_node, M.find_node map leg.to_node) with
  | Some a, Some b -> draw_route_leg buf a b leg
  | _ -> ()

let render_node buf (node : M.node) =
  let fill = node_color node.kind in
  let label = escape_xml node.id in
  Printf.bprintf buf
    "  <circle cx=\"%.1f\" cy=\"%.1f\" r=\"%.1f\" fill=\"%s\" \
     stroke=\"#ffffff\" stroke-width=\"1.5\"/>\n"
    node.pos.x node.pos.y layout.node_radius fill;
  Printf.bprintf buf
    "  <text x=\"%.1f\" y=\"%.1f\" font-family=\"monospace\" font-size=\"11\" \
     fill=\"#212529\">%s</text>\n"
    (node.pos.x +. layout.label_dx)
    (node.pos.y +. layout.label_dy)
    label

let render ?(route = []) (map : M.t) =
  let vx, vy, vw, vh = bounds_of_nodes map.nodes in
  let buf = Buffer.create layout.initial_buffer_bytes in
  Printf.bprintf buf
    "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"%.1f %.1f %.1f %.1f\" \
     width=\"%.0f\" height=\"%.0f\">\n"
    vx vy vw vh vw vh;
  add_defs buf;
  Printf.bprintf buf
    "  <rect x=\"%.1f\" y=\"%.1f\" width=\"%.1f\" height=\"%.1f\" \
     fill=\"#f8f9fa\"/>\n"
    vx vy vw vh;
  Printf.bprintf buf
    "  <text x=\"%.1f\" y=\"%.1f\" font-family=\"sans-serif\" font-size=\"13\" \
     font-weight=\"bold\" fill=\"#212529\">%s / %s</text>\n"
    (vx +. layout.title_x) (vy +. layout.title_y) (escape_xml map.game)
    (escape_xml map.area);
  List.iter (render_edge buf map) map.edges;
  List.iter (render_route_leg buf map) route;
  List.iter (render_node buf) map.nodes;
  Buffer.add_string buf "</svg>\n";
  Buffer.contents buf

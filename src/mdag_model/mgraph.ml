module type VERTEX = Graph.Sig.VERTEX with type t = string and type label = string

module Vertex : VERTEX = struct
  type t = string
  type label = string

  let create (value : label) : t =
    value

  let label (vertex : t) : label =
    vertex

  let compare = String.compare
  let hash = Hashtbl.hash
  let equal = String.equal
end

module type S = sig

  module V : VERTEX
  module G : Graph.Sig.G
  module Topo : module type of Graph.Topological.Make(G)
  type vertex = V.t
  type graph = G.t

  val list_vertices : graph -> vertex list
  val markov_blanket_of : vertex -> graph -> vertex list
  val markov_pillow_of : vertex -> graph -> vertex list
  
end

module type DAG = sig

  include S
  val parent_of : vertex -> graph -> vertex list
  val children_of : vertex -> graph -> vertex list
  
end

module type MAKE_DAG = functor (Ve : VERTEX) -> DAG
  with module V = Ve
  and module G = Graph.Imperative.Digraph.Concrete(Ve)
  and type vertex = Ve.t

module Make_DAG : MAKE_DAG = functor (Ve : VERTEX) -> struct

  module V = Ve
  module G = Graph.Imperative.Digraph.Concrete(Ve)
  module Topo = Graph.Topological.Make(G)

  type vertex = V.t
  type graph = G.t

  let list_vertices (g : graph) : vertex list =
    Topo.fold (fun v acc -> v :: acc) g [] |> List.rev

  let parent_of (v : vertex) (g : graph) : vertex list =
    G.pred_e g v |> List.map (fun ed -> G.E.src ed)
  
  let children_of (v : vertex) (g : graph) : vertex list =
    G.succ_e g v |> List.map (fun ed -> G.E.dst ed)

  let markov_blanket_of (v : vertex) (g : graph) : vertex list =
    let parents_of_children_of_v = 
      List.map (fun w -> parent_of w g) (children_of v g)
      |> List.flatten |> List.sort_uniq V.compare
    in
    List.filter (fun w -> not (V.equal w v)) parents_of_children_of_v

  let markov_pillow_of (v : vertex) (g : graph) : vertex list =
    let mb_v = markov_blanket_of v g
    and topo_prec_v =
      Topo.fold (fun w ls -> if (List.mem v ls) then ls else w :: ls) g []
    in List.filter (fun w -> List.mem w topo_prec_v) mb_v
    (* let mb_v = markov_blanket_of v g
    and prec_v = G.pred g v
    in List.filter (fun w -> List.mem w prec_v) mb_v *)
  
end

module type UG = sig

  include S
  val neighbor_of : vertex -> graph -> vertex list

end

module type MAKE_UG = functor (Ve : VERTEX) -> UG
  with module V = Ve
  and module G = Graph.Imperative.Graph.Concrete(Ve)
  and type vertex = Ve.t

module Make_UG : MAKE_UG = functor (Ve : VERTEX) -> struct

  module V = Ve
  module G = Graph.Imperative.Graph.Concrete(Ve)
  module Topo = Graph.Topological.Make(G)

  type vertex = V.t
  type graph = G.t

  let list_vertices (g : graph) : vertex list =
    Topo.fold (fun v acc -> v :: acc) g []

  let neighbor_of (v : vertex) (g : graph) : vertex list =
    G.pred_e g v |> List.map (fun ed -> G.E.dst ed)

  let markov_blanket_of (v : vertex) (g : graph) : vertex list =
    neighbor_of v g

  let markov_pillow_of (v : vertex) (g : graph) : vertex list =
    let mb_v = markov_blanket_of v g
    and topo_prec_v =
      Topo.fold (fun w ls -> if (List.mem v ls) then ls else w :: ls) g []
    in List.filter (fun w -> List.mem w topo_prec_v) mb_v

end

type vertex = Vertex.t
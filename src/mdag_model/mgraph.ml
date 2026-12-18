module Vertex : (Graph.Sig.VERTEX with type t = string) = struct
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

module MDag = Graph.Imperative.Digraph.Concrete(Vertex)

type vertex = Vertex.t
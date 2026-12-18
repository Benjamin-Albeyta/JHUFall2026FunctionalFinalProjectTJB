module Vertex : (Graph.Sig.VERTEX with type t = string)
module MDag : module type of Graph.Imperative.Digraph.Concrete(Vertex)

type vertex = Vertex.t
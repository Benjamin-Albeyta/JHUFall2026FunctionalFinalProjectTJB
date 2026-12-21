(** Signature for Vertex *)
module type VERTEX = Graph.Sig.VERTEX with type t = string and type label = string

module Vertex : VERTEX
(* module Vertex : (Graph.Sig.VERTEX with type t = string) *)

(** Signature for Abstract Graph *)
module type S = sig

  module V : VERTEX
  module G : Graph.Sig.G
  module Topo : module type of Graph.Topological.Make(G)
  type vertex = V.t
  type graph = G.t

  (** Given a DAG [g], return the vertex list of [g]. The list is ordered topologically. *)
  val list_vertices : graph -> vertex list

  (** Return the Markov blanket of vertex [v] in the graph [g], denoted {%latex: mb(v)%}.
  In a DAG, the Markov blanket of v is the vertex set
  {%latex: pa(ch(v)) \setminus \{v\})%}, where {%latex: ch(v)%} is the set of children
  of v, and the parents of a set {%latex: pa(S) = \cup_{s \in S} pa(s)%} is the union
  of parents of its elements.

  In an UG, the Markov blanket of v is the set of all [v]'s neighbors. *)
  val markov_blanket_of : vertex -> graph -> vertex list

  (** Return the Markov pillow of vertex [v] in the graph [g], where
  Markov pillow is the Markov blanket intersecting the precedent of [v] according to
  a topological ordering, {%latex: mp(v) = mb(v) \cap prec(v)%}. *)
  val markov_pillow_of : vertex -> graph -> vertex list
  
end

(** Signature for Directed Acyclic Graph (DAG) *)
module type DAG = sig

  include S

  (** Return the list of parents of [v] in the DAG [g] *)
  val parent_of : vertex -> graph -> vertex list

  (** Return the list of children of [v] in the DAG [g] *)
  val children_of : vertex -> graph -> vertex list
  
end

module type MAKE_DAG = functor (Ve : VERTEX) -> DAG
  with module V = Ve
  and module G = Graph.Imperative.Digraph.Concrete(Ve)
  and type vertex = Ve.t

module Make_DAG : MAKE_DAG

(** Signature for Undirected Graph (UG) *)
module type UG = sig

  include S

  (** Return the list of neighbor of [v] in the UG [g] *)
  val neighbor_of : vertex -> graph -> vertex list

end

module type MAKE_UG = functor (Ve : VERTEX) -> UG
  with module V = Ve
  and module G = Graph.Imperative.Graph.Concrete(Ve)
  and type vertex = Ve.t

module Make_UG : MAKE_UG

type vertex = Vertex.t
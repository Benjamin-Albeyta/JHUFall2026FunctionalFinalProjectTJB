(** {2 Example of data} *)

type datum = Processing.Cell.datum =
  | IntCell of int
  | StringCell of string
  | BoolCell of bool
  | FloatCell of float

module type DATUM = sig
  type t = datum
  val to_string : t -> string
  val compare : t -> t -> int
  val hash : t -> int
  val equal : t -> t -> bool
end

module type INDICATOR = sig
  type t
  val compare : t -> t -> int
  val hash : t -> int
  val equal : t -> t -> bool
end

(** {2 Definition of `Model`} *)

module type GRAPHICAL_MODEL = sig

  module Datum : DATUM
  module V : Graph.Sig.VERTEX
  module G : module type of Graph.Imperative.Digraph.Concrete(V)
  module Vmap : module type of Map.Make(V)
  module Topo : module type of Graph.Topological.Make(G)

  type datum = Datum.t
  type data = datum iarray
  type datamap = data Vmap.t
  type dataopt = (datum option) iarray
  type dataopt_map = dataopt Vmap.t
  type vertex = V.t

  val csvs_to_graph :
    (string -> vertex) ->
    string ->
    string ->
    (G.t, string) result

  module DatumIarray : sig
    type t = data
    val compare : t -> t -> int
  end

  module P : module type of Pmf.Make(Datum)
  module CP : module type of Cpmf.Make(DatumIarray)(Datum)

  type dist = Prob of P.t | CondProb of CP.t
  type t = dist Vmap.t

  val empty_datamap : datamap

  val dataoptmap_to_datamap : dataopt_map -> datamap
  val make_missing : (vertex * vertex) list -> datamap -> dataopt_map

  val assign_state_dict : vertex -> data -> datamap -> datamap
  (** If [s] is a state_dict - a map from vertices to lists of their possible values,
  [v] is a vertex and [values] is a list of possible values of [v],
  [assign_state_dict v values s] returns a new state_dict with all the bindings from [s],
  except that the binding of [v] is [values]. *)

  val get_state_dict : datamap -> datamap
  (** If [df] is a data table (a map from vertex to column = list of datum),
  [get_state_dict df g] returns a state_dict - a map from vertices to lists of their
  possible values *)

  val get_random_dgp : datamap -> G.t -> t
  (** Suppose [s] is a state_dict - a map from vertices to lists of their possible values,
  e.g., [v1] maps to [[1;2;3]], [v2] maps to [["a";"b";"c";"d"]],
  [get_random_dgp s g] returns a DGP Markov to the graph [g]. The values of this
  dgp are random, and the probability/conditional probability p(v | pa) involved
  are positive for all values of [v] and [pa]. In the above example, if [v2] is the only
  parent of [v1], then that means [p(v1|v2) > 0] for all values of [v1], [v2]. *)

  val fit_complete_case : datamap -> G.t -> t
  (** If [df] is a data table (a map from vertex to column = list of datum)
  without missing value, [fit_complete_case df g] returns a DGP Markov to the graph [g]
  by counting the data. This is maximum likelihood estimate in finite variable cases. *)

  val sample_a_var : int -> G.t -> t -> vertex -> datamap -> datamap
  (**
      Let [n] be a number of values to sample, [dgp] is the distribution map
      associated to the DAG [g], [v] is a vertex subjected to sampling, and
      [datamap_in] is the "data table obtained so far", usually by sampling over
      other vertices before [v] in the graph.

      [sample_a_var n g dgp v datamap_in] returns a new [datamap],
      which is exactly like [datamap_in] but with one additional bindings [(v, new_col)].
      [new_col] is a list of [datum] (value) that [v] can take, obtained by sampling
      from the probability/conditional probability associated to [v] as given in [dgp].

      Mathematically, let $p(V | PA)$ be the probability/conditional probability
      associated to [v] in the DAG [g], where $PA$ denotes the parents of [v] in [g],
      this function sample [n] values
      \[
        v_i ~ p(V | PA = pa_i),    i = 1, ..., n
      \]
      The [pa_i] is the ith-value for [PA] taken from [datamap_in].
    *)

  val sample : int -> G.t -> t -> datamap
  val impute : dataopt_map -> G.t -> t -> datamap

end

module type MAKEDAGMODEL = functor
  (Datum : DATUM) (V : Graph.Sig.VERTEX)
  -> GRAPHICAL_MODEL
  with module Datum = Datum and module V = V

module Datum : DATUM

module Vertex : Graph.Sig.VERTEX with type t = string

module MakeDagModel : MAKEDAGMODEL 

module M : GRAPHICAL_MODEL
  with module Datum = Datum
   and module V = Vertex

(* module type MODEL = sig

  type x
  (** Type of the X(1) variable represented by vertex *)
  type r
  (** Type of the R variable represented by vertex *)
  type vertex
  (** Variant type of variable represented by vertex *)
  type graph
  (** Type of the m-DAG graph *)
  type datum
  (** A row of data *)
  type data = datum list
  (** A table of data *)

  type t
  (** Type of a [dag_model] is just a map from [vertex] to [prob] *)

  type prob
  (** Type of the probability distribution p(X | Y) *)

  val init_parameterization : graph -> t
  (**
    [init_parameterization gg] returns the parameterization map.
    In a DAG model, this is the map from [vertex] to [prob]
    representing the distribution [p(v | parents of v in g)].
    The values of the dag_factor are initialized randomly.
    Example:
      A is mapped to p(A),
      B is mapped to p(B | A),
      C is mapped to p(C | A, B).
    Given a data point (A=a, B=b, C=c), these cmpfs can be used to compute the probability
    p(A=a, B=b, C=c).
  *)

  val fit : data -> graph -> t
  (** [fit dd gg] returns the MLE estimate [p] of the model associated with the graph [gg] *)

  val sample : int -> t -> data
  (** [sample n p] returns a data [d] of length [n] by sampling from the given model [p]. *)

  val impute : int -> data -> t -> data
  (** [sample n p] returns a data [d] of length [n] by sampling from the given model [p]. *)

end

(**
  [MAKEDF] is a functor that turn a module of X(1) variables and a module of R variables
  to the module of DAG model over {X(1), R}, with the PM factorization.
*)
module type MAKEDF = functor (Xx : COMPARABLE) (Rr : COMPARABLE) -> DF

module MakeDF : MAKEDF

(**
  The statistical model relative to an m-DAG, with pattern-mixture factorization.
*)
module type PM = sig

  type x
  (** Type of the X(1) variable represented by vertex *)
  type r
  (** Type of the R variable represented by vertex *)
  type v
  (** Variant type of variable represented by vertex *)
  type pat = { r1 : r ; r2 : r ; r3 : r }
  (** Type of a pattern, which is just an ordered tuple *)
  type g
  (** Type of the m-DAG graph *)
  type pg
  (** Type of the pattern graph *)
  type datum = { x1 : x ; x2 : x ; x3 : x 
               ; r1 : r ; r2 : r ; r3 : r }
  (** A row of data *)
  type data = datum list
  (** A table of data *)

  type t
  (** Type of a [dag_model] is just a map from vertex to cpmf *)

  type cpmf
  (** Type of the cpmf *)

  val pattern_dag : g -> pg
  (**
    [pattern_dag g pg] construct a pattern graph [pg] from [g].
    Example: graph G X -> Y -> Rx <- Ry has pattern graph
              (1,1)
              /   \
          (0,1)   (1,0)
              \   /
              (0,0)
  *)

  val gibbs : v -> g -> cpmf
  (**
    [gibbs v g] returns the cpmf p(v | markov blanket of v in g).
    Example: graph G X -> Y -> Rx <- Ry.
    [gibbs Rx G] gives the cpmf representing p(Rx | Y, Ry).
  *)

  val model : g -> t
  (**
    [model gg] returns the map: vertex to gibbs, represented by the dag [gg].
  *)

  val fit_gibbs : data -> pg -> v -> t -> t
  (**
    [fit_gibbs var pat m dd patg] returns a new [m'] such that the gibbs factor corresponding to
    vertex [var] under pattern [pat] in the original model [m], using the supplied data and the pattern graph.
  *)

  val fit : data -> pg -> g -> t
  (**
    [fit dd gg] returns the MLE estimate [p] of the model associated with the graph [gg].
    This entails calling [fit_gibbs] and invoke Gibbs sampling.
  *)

  val sample : int -> t -> data
  (** [sample n p] returns a data [d] of length [n] by sampling from the given model [p]. *)

  val csample : v list -> int -> t -> data
  (** [csample vv n p] returns a data [d] of length [n] by sampling from the given model [p],
  conditioning on the given values [vv]. *)
end

(**
  [MAKEDF] is a functor that turn a module of X(1) variables and a module of R variables
  to the module of DAG model over {X(1), R}, with the PM factorization.
*)
module type MAKEPM = functor (Xx : COMPARABLE) (Rr : COMPARABLE) -> PM

module MakePM : MAKEPM *)
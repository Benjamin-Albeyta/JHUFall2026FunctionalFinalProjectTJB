(** {1 Probability functions on Data} *)

module P : module type of Pmf.Make(Datum)
module CP : module type of Cpmf.Make(Make_Data(Datum))(Datum)
module Joint : module type of Pmf.Make(Make_Data(Datum))

(** {1 Variable (Vertex)} *)

module Vertex : (Graph.Sig.VERTEX with type t = string)

(**
  {1 Statistical Model}

  {2 Background}
  Let {%latex: \mathbf{V} = \{V_1, \ldots, V_N\}%} be a set of variables.
  A {b Statistical Model} on {%latex: \mathbf{V}%} is a set of joint distributions
  {%latex: \{p_{\theta}(\mathbf{V}) \mid \theta \in \Theta \}%},
  indexed by a parameter {%latex: \theta%}.
  The map from {%latex: \theta%} to {%latex: p_{\theta}(\mathbf{V})%} is 1-to-1, called
  the parameterization map [pmap], and {%latex: \theta%} is called the parameterization.
  It should be possible to obtain the best fitting {%latex: \theta%} given data sample of
  {%latex: \mathbf{V}%}, called the maximum likelihood estimate {%latex: \theta_{MLE}%}.
  The joint distribution {%latex: p_{\theta_{MLE}}(\mathbf{V})%} is the closest
  distribution in the model to the given data, in the sense that this is the distribution
  most likely to produce the data, compared to all other distributions in the model.

  {2 Interface Overview}
  This module is an abstract module type for a statistical model.
  - Parameterization has abstract type [t].
  - Joint distribution has type [joint],
  which is the type of maps from vector-values of {%latex: \mathbf{V}%} to float numbers.
  - [pmap theta] returns the joint distribution assoc. to the parameterization [theta].
  - [fit datatable] returns a fitted parameterization [theta] given [datatable].
*)
module type STAT_MODEL = sig

  (** Governing operations on data cell's value *)
  (* module Datum : DATUM *)

  (** Governing operations on variables/vertices *)
  module V : Graph.Sig.VERTEX

  (** Governing operations on maps on variables/vertices *)
  module Vmap : module type of Map.Make(V)

  (** Governing operations on non-negative function/probability distribution on [Datum].
  Example: p(V1), p(V2), ... *)
  module P : module type of Pmf.Make(Datum)

  (** Governing operations on non-negative indexed function/conditional probability
  distribution on [Datum] conditioned on [DatumIarray]. Example p(V1 | V2, V3). *)
  module CP : module type of Cpmf.Make(Make_Data(Datum))(Datum)

  (** Governing operations on non-negative function/probability distribution on
  [Data]. Example: the entire joint distribution p(V1, ..., Vn). *)
  module Joint : module type of Pmf.Make(Make_Data(Datum))

  (** type of the data cell's value *)
  type datum

  (** [datamap] can be used to represent
  (i) a statemap -- the map from vertices to the lists of all possible values,
  (ii) a data table -- the map from vertices to data columns of those variables. *)
  type datamap = data Vmap.t

  (** Similar to type [datamap], but value in [data] can be missing. *)
  type dataopt_map = dataopt Vmap.t

  (** A graph vertex is also a variable and a column in the input data table *)
  type vertex = V.t

  (* * Comparable module for [data]
  module DatumIarray : sig
    type t = data
    val compare : t -> t -> int
  end
 *)

  (** Either a function or a conditional function. *)
  type dist = Prob of P.t | CondProb of CP.t

  (** The type of the parameterzation. For every statistical model,
  the joint distribution IS a parameterization.  This is a huge table.
  Graphical models reduce this table to smaller parameters due to additional constraints,
  and their implementations should rewrite this type to be more clever. *)
  type t

  val empty_datamap : datamap

  (** Given a map [df] from keys to columns of values, a list of keys [v_ls],
    [to_list_find [v1;v4;v3] df] first finds the columns of values bound to those keys,
    e.g., [col1;col4;col3]. Then, with the assumption that these columns have equal
    length, turn the list of columns to the list of rows. *)
  val to_list_find : vertex list -> 'a iarray Vmap.t -> 'a iarray iarray

  (** Helper function converting data table of type [dataopt_map] to data table of type
  [datamap]. Fail if input table has missing data. *)
  val dataoptmap_to_datamap : dataopt_map -> datamap

  (** Given a list [l] of vertex pairs [(Xi, Ri)] and fully observed data table [df],
  [make_missing l df] returns a data table with missing data by applying consistency rule.
  For each [i] and each pair values [(xi, ri)],
  - If [ri == 1] then value [xi] is kept.
  - If [ri == 0] then replace [xi] with the missing value symbol.
  Fail if any vertex in [l] is not a column in [df]. *)
  val make_missing : (vertex * vertex) list -> datamap -> dataopt_map

  (** A statemap is a map from vertices to lists of their possible values.
  Given a statemap [s], a vertex [v] and a list [l] of possible values of [v],
  [assign_statemap v l s] returns a new statemap with all the bindings from [s],
  except that the binding of [v] is [l]. *)
  val assign_statemap : vertex -> data -> datamap -> datamap

  (** A statemap is a map from vertices to lists of their possible values.
  A data table is a map from vertices to lists of their possible values. column
  If [df] is a data table (= list of datum), [get_statemap df g] extracts unique values
  of each variable and returns the statemap. *)
  val data_to_statemap : datamap -> datamap

  val statemap_to_jointstate : vertex list -> datamap -> data list

  (** Suppose [s] is a statemap - a map from vertices to lists of their possible values,
  e.g., [v1] maps to [[1;2;3]], [v2] maps to [["a";"b";"c";"d"]],
  [get_random_params s] returns a random parameterization.*)
  val get_random_params : datamap -> t

  (** If [df] is a fully observed data table (a map from vertex to column of type [data]),
  [fit_complete_case df] returns a maximum likelihood estimate of the parameterization. *)
  val fit_complete_case : datamap -> t

  (** Given a paramterization [theta], [get_joint theta] returns the
  joint distribution {%latex: p_{\theta}(\mathbb{V})%} over all variables. *)
  val get_joint : t -> Joint.t

  (** Given a joint distribution [p], [marginalize v p] returns the
  probability distribution {%latex: p(V)%} over vertex [v]. *)
  val marginalize : vertex -> Joint.t -> P.t

  (** Given a joint distribution [p], [get_cond_prob head tail p] returns the
  conditional distribution {%latex: p(head | tail)%}. *)
  val condition : vertex -> vertex list -> Joint.t -> CP.t

end

module type MAKE_STATMODEL =
  functor (Datum : DATUM) (V : Graph.Sig.VERTEX) -> STAT_MODEL
  with type datum = datum and module V = V

module Make_StatModel : MAKE_STATMODEL 
(*

(**
  {1 Graphical Model}

  {2 Background}
  A {b Graphical Model} is a statistical model {!type:STAT_MODEL} subjected to
  additional graphical constraints. Specifically, the input graph {%latex: g%} decides
  the model parameterization {%latex: \theta%} and the parameterization map [pmap].
  For example:
  
  + For the Directed Acyclic Graph (DAG) {%latex: A \rightarrow B \rightarrow C%}:
    - a parameterization is the set of distribution functions
    {%latex: \theta = \{p(A), p(B|A), p(C|B)\} %}, called the DAG factors.
    - to get the joint distribution, simply multiply the DAG factors together
    {%latex: p_{\theta}(ABC) = p(A) p(B|A) p(C|B)%}.
  + For the Undirected Graph (UG) {%latex: A - B - C%}:
    - a parameterization is the set of potential functions
    {%latex: \theta = \{\phi(A), \phi(B), \phi(C), \phi(AB), \phi(BC)\} %}.
    - to get the joint distribution, first find the normalization constant
    {%latex: Z_{\theta} = \sum_{ABC} \phi(A) \phi(B) \phi(C) \phi(AB) \phi(BC)%},
    then the joint distribution is
    {%latex: p_{\theta}(ABC)= \phi(A) \phi(B) \phi(C) \phi(AB) \phi(BC) / Z_{\theta}%}.

  {2 Interface Overview}
  This module is an abstract module type for a graphical model.
  - Take as input a graph module [G], whose graph has abstract type [G.t],
  which determines the type of graphs for subsequent operations.
  - Parameterization has abstract type [t]. Internal implementation is graph's specific.
  - Functions [get_joint, get_prob, get_cond_prob, get_random_params, fit_complete_case]
  are shadowed as they now receive a graph as an additional input.
*)
module type GRAPHICAL_MODEL = sig

  include STAT_MODEL
  (* module G : Graph.Sig.G *)
  module G : module type of Graph.Imperative.Digraph.Concrete(V)
  (* module Topo : Graph.Topological.G *)
  module Topo : module type of Graph.Topological.Make(G)

  val list_vertices : G.t -> vertex list
  (** Given a DAG [g], return the vertex list of [g]. The list is ordered topologically. *)

  val get_random_params : datamap -> G.t -> t
  (** Suppose [s] is a statemap - a map from vertices to lists of their possible values,
  e.g., [v1] maps to [[1;2;3]], [v2] maps to [["a";"b";"c";"d"]],
  [get_random_params s g] returns a random parameterization Markov to the graph [g].
  The values of this params are random, and the probability/conditional probability
  p(v | pa) involved are positive for all values of [v] and [pa].
  For example, if [v2] is the only parent of [v1],
  then that means [p(v1|v2) > 0] for all values of [v1], [v2]. *)

  val fit_complete_case : datamap -> G.t -> t
  (** If [df] is a fully observed data table (a map from vertex to column of type [data]),
  and [g] is a graph, [fit_complete_case df g] returns a maximum likelihood estimate
  of the parameterization relative to the graph [g]. *)

  val get_joint : G.t -> t -> Joint.t
  (** Given a paramterization [theta] and a graph [g], [get_joint theta] returns the
  joint distribution {%latex: p_{\theta}(\mathbb{V})%} over all variables. *)

  val markov_pillow : vertex -> vertex list

  val markov_blanket : vertex -> vertex list

end

module type MAKE_DAGMODEL =
  functor (Datum : DATUM) (V : Graph.Sig.VERTEX) -> GRAPHICAL_MODEL
  with module Datum = Datum and module V = V

module Make_DAGModel : MAKE_DAGMODEL 

(**
  {1 Sampling}

  {2 Background}
  Let {%latex: \mathbf{V} = \{V_1, \ldots, V_n\}%} be a set of variables.
  Given a joint distribution {%latex: p(\mathbf{V})%}, we want to sample
  data from it. Moreover, if we have a data table with missing values, we want to sample
  data from this joint distribution conditional on the given values in the table, and
  fill in new sampled values to the missing places.
  This module contains various functions to do so.

  {2 Interface Overview}
  + chain rule imputation
    + Given an ordering of the vertices, e.g., {%latex: V_1 < V_2 < V_3 %},
    + First sample {%latex: p(V_1)%} to fill in the missing values in the column of [V1].
    + Next, considering all the pairs [(v1, v2)] where [v1] is from column [V1] and
    [v2] is from column [V2]. Due to previous step, [v1] is always a non-missing value
    (either an input value or a sampled value). If [v2] is a missing value, then
    sample a value from {%latex: p(V_2 | V_1 = v1)%} and substitute into [v2].
    + Repeat this process for [V3]: consider any [(v1, v2, v3)], if [v3] is missing,
    then sample from {%latex: p(V_3 | V_1 = v1, V_2 = v2)%}.
    + Finally, return the data table without missing values.
  + Multiple Imputation via Chain Equation (MICE)
    + Keep track of which cells have missing values.
    + For any {%latex: V_i%}, let {%latex: \mathcal{V}_i%} be its set of observed values.
    Replace missing values for {%latex: V_i%} by random values from
    {%latex: \mathcal{V}_i%}, i.e., sample from a uniform distribution.
    + For each data row {%latex: (v_1, \ldots, v_n)%}
      + We know which cells originally have missing values.
      Suppose {%latex: \{i, j, k\}%} are the indices of all such cells.
      + Do the following until convergence (Gibbs sampling)
        + sample {%latex: v_i' \sim p(V_i | V_{-i} = v_{-i})%}, where
        {%latex: V_{-i} = \{V_1, \ldots, V_n\} \setminus \{V_i\}%} are all the other
        vertices, and {%latex: v_{-i} = \{v_1, \ldots, v_n\} \setminus \{v_i\}%} are
        their values. Then replace the value {%latex: v_i%} of {%latex: V_i%}
        in the data row with {%latex: v_i'%}.
        + sample {%latex: v_j' \sim p(V_j | V_{-ij} = v_{-ij}, V_{i} = v_i')%}
        and replace {%latex: v_j%} with {%latex: v_j'%}.
        + sample
        {%latex: v_k' \sim p(V_k | V_{-ijk} = v_{-ijk}, V_{i} = v_i', V_{i} = v_i')%}
        and replace {%latex: v_k%} with {%latex: v_k'%}.
    + Finally, return the data table without missing values.
*)
module type SAMPLING = sig

  include STAT_MODEL

  val cond_sample : vertex -> vertex list -> t -> datamap -> datamap
  (**
    Given a vertex [v], a vertex list [ls], a parameterization [theta],
    and a data table [df], [cond_sample n v ls theta df] samples a new column of values
    for [v] and replace the binding of [v] in [df] with this new column.
    In particular,
    + For each row i,
      - Let [ai, bi, ..., zi] be the vector-values of the variables in [ls] for row i-th.
      - Sample a value [vi] for [v] from the conditional distribution
      p(v | ai, bi, ..., zi), or the marginal distribution p(v) when [ls] is empty.
    + Group the values [vi] in correct row order, obtain a column [col_v'].
    + Replace the value [col_v] of the binding of [v] in [df] with [col_v'].
    + Return the new [datamap].
  *)

  (**
    Given a list [l] of ([vertex], [vertex list]) pairs, a parameterization [theta],
    and a data table [df], [gibbs_sample l theta df] samples a new column of values
    for [vi] in each pair [(vi, lsi)] of [l], and replace the binding of these
    [vi] in [df] with their new columns.
    In particular, 
    + For each row i,
      - Let [ai, bi, ..., zi] be the vector-values of the variables in [ls] for row i-th.
      - Sample a value [vi] for [v] from the conditional distribution
      p(v | ai, bi, ..., zi), or the marginal distribution p(v) when [ls] is empty.
    + Group the values [vi] in correct row order, obtain a column [col_v'].
    + Replace the value [col_v] of the binding of [v] in [df] with [col_v'].
    + Return the new [datamap].
  *)
  val gibbs_sample : (vertex * (vertex list)) list -> t -> datamap -> datamap

  val sample : int -> t -> datamap

  val chain_rule_impute : dataopt_map -> t -> datamap
  (**
    [chain_rule_impute table g t] returns another data table [table'].
    - given an ordering of the vertices, e.g., {%latex: V_1 < V_2 < V_3 %},
    - first sample {%latex: p(V_1)%} to fill in the missing values in the column of [V1].
    - consider all the pairs [(v1, v2)] where [v1] is from column [V1] and
    [v2] is from column [V2]. Due to previous step, [v1] is always a non-missing value
    (either an input value or a sampled value). If [v2] is a missing value, then
    sample a value from {%latex: p(V_2 | V_1 = v1)%} and substitute into [v2].
    - repeat this process for [V3]: consider any [(v1, v2, v3)], if [v3] is missing,
    then sample from {%latex: p(V_3 | V_1 = v1, V_2 = v2)%}.
    - return the data table without missing values.
  *)

  val mice_impute : dataopt_map -> t -> datamap

end
*)
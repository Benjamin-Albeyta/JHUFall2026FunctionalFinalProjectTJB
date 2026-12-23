(** {1 Probability functions on Data} *)
open Data
open Processing
open Mgraph

module Data : module type of Make_Data(Datum)

(** Governing operations on non-negative function/probability distribution on [Datum].
Example: p(V1), p(V2), ... *)
module P : module type of Pmf.Make(Datum)

(** Governing operations on non-negative indexed function/conditional probability
distribution on [Datum] conditioned on [DatumIarray]. Example p(V1 | V2, V3). *)
module CP : module type of Cpmf.Make(Data)(Datum)

(** Governing operations on non-negative function/probability distribution on
[Data]. Example: the entire joint distribution p(V1, ..., Vn). *)
module Joint : module type of Pmf.Make(Data)

(** Either a function or a conditional function. *)
type dist = Prob of P.t | CondProb of CP.t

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

  (** The type of the parameterzation. For every statistical model,
  the joint distribution IS a parameterization.  This is a huge table.
  Graphical models reduce this table to smaller parameters due to additional constraints,
  and their implementations should rewrite this type to be more clever. *)
  type t

  (** Given a map [df] from keys to columns of values, a list of keys [v_ls],
    [to_list_find [v1;v4;v3] df] first finds the columns of values bound to those keys,
    e.g., [col1;col4;col3]. Then, with the assumption that these columns have equal
    length, turn the list of columns to the list of rows. *)
  (* val to_list_find : vertex list -> 'a Table.t -> 'a Table.t *)

  (** Given a list [l] of vertex pairs [(Xi, Ri)] and fully observed data table [df],
  [make_missing l df] returns a data table with missing data by applying consistency rule.
  For each [i] and each pair values [(xi, ri)],
  - If [ri == 1] then value [xi] is kept.
  - If [ri == 0] then replace [xi] with the missing value symbol.
  Fail if any vertex in [l] is not a column in [df].
  Example: [make_missing [["X1"; "R1"] ; ["X2"; "R2"]] df] gives
    |    | X1  | X2  | R1  | R2  |         |    |  X1  |  X2  |
    |----|-----|-----|-----|-----|         |----|------|------|
    | 1  | "a" | "e" |  1  |  1  |         | 1  | "a"  | "e"  |
    | 2  | "b" | "f" |  1  |  0  |   ==>   | 2  | "b"  | None |
    | 3  | "c" | "g" |  0  |  1  |         | 3  | None | "g"  |
    | 4  | "d" | "h" |  0  |  0  |         | 4  | None | None |
  *)
  val make_missing : (vertex * vertex) list -> datum Table.t -> datumopt Table.t

  (** A statemap is a map from vertices to lists of their possible values.
  Given a statemap [s], a vertex [v] and a list [l] of possible values of [v],
  [assign_statemap v l s] returns a new statemap with all the bindings from [s],
  except that the binding of [v] is [l]. *)
  val assign_statemap : vertex -> data -> data Vmap.t -> data Vmap.t

  (** A statemap is a map from vertices to lists of their possible values.
  A data table is a map from vertices to lists of their possible values. column
  If [df] is a data table (= list of datum), [get_statemap df g] extracts unique values
  of each variable and returns the statemap. *)
  val data_to_statemap : datum Table.t -> data Vmap.t

  val statemap_to_jointstate : vertex list -> data Vmap.t -> data list

  (** Suppose [s] is a statemap - a map from vertices to lists of their possible values,
  e.g., [v1] maps to [[1;2;3]], [v2] maps to [["a";"b";"c";"d"]],
  [get_random_params s] returns a random parameterization.*)
  (* val get_random_params : datamap -> t *)

  (** If [df] is a fully observed data table (a map from vertex to column of type [data]),
  [fit_complete_case df] returns a maximum likelihood estimate of the parameterization. *)
  val fit_complete_case : datum Table.t -> t

  (** Given a paramterization [theta], [get_joint theta] returns the
  joint distribution {%latex: p_{\theta}(\mathbb{V})%} over all variables. *)
  val get_joint : t -> Joint.t

  (** Given a joint distribution [p], [marginalize v p] returns the
  probability distribution {%latex: p(V)%} over vertex [v]. *)
  (* val marginalize : vertex -> Joint.t -> P.t *)

  (** Given a joint distribution [p], [get_cond_prob head tail p] returns the
  conditional distribution {%latex: p(head | tail)%}. *)
  (* val condition : vertex -> vertex list -> Joint.t -> CP.t *)

end

module StatModel : STAT_MODEL 

(**
  Signature for the DF method

  {1 Directed Acyclic Graph Model (DAG Model)}

  {2 Background}
  A {b DAG Model} relative to a graph {%latex: G%} is parameterized by the set
  of DAG factors {%latex: \{ p(v \mid pa(v)) \mid \forall \text{vertex } v \in G \} %}.

  Example: For the Directed Acyclic Graph (DAG) {%latex: A \rightarrow B \rightarrow C%}:

  - a parameterization is the set of distribution functions
  {%latex: \theta = \{p(A), p(B|A), p(C|B)\} %}, called the DAG factors.
  - to get the joint distribution, simply multiply the DAG factors together
  {%latex: p_{\theta}(ABC) = p(A) p(B|A) p(C|B)%}.

  Given an element {%latex: p(\mathbf{V}) %} of the DAG model,
  sampling and imputation work according to the DAG factorization (DF).

  {2 Interface Overview}
  - Take as input a vertex module [Ve], create the graph module [G], and then a graph
  has type [G.t].
  - Parameterization has abstract type [t].
  - Functions [get_joint, get_random_params, fit_complete_case, impute]
*)
module type DAG_MODEL = sig

  module G : module type of Make_DAG(Vertex)

  (** The type of the DAG parameterization *)
  type t

  (** [to_vmap theta] returns a map from [vertex] to distribution [dist] p(v | pa(v)).
  This is exactly the parameterization [theta] under the hood. *)
  val to_vmap : t -> dist Vmap.t

  (** Given a paramterization [theta] and a graph [g], [get_joint theta] returns the
  joint distribution {%latex: p_{\theta}(\mathbb{V})%} over all variables in [g]. *)
  (* val get_joint : G.t -> t -> Joint.t *)

  (** Suppose [s] is a statemap - a map from vertices to lists of their possible values,
  e.g., [v1] maps to [[1;2;3]], [v2] maps to [["a";"b";"c";"d"]],
  [get_random_params s g seed] returns a random parameterization Markov to the graph [g].
  The values of this params are random, and the probability/conditional probability
  p(v | pa) involved are positive for all values of [v] and [pa].
  For example, if [v2] is the only parent of [v1],
  then that means [p(v1|v2) > 0] for all values of [v1], [v2]. *)
  val get_random_params : data Vmap.t -> G.graph -> int -> t

  (** If [df] is a fully observed data table and [g] is a DAG,
  [fit_complete_case df g] returns a maximum likelihood estimate
  of the DAG parameterization relative to the graph [g]. *)
  val fit_complete_case : datum Table.t -> G.graph -> t

  (** If [df] is a missing data table and [g] is a DAG,
  [fit_complete_case df g] returns a maximum likelihood estimate
  of the DAG parameterization relative to the graph [g]. In particular, for each
  [v], it obtains the complete case data set for [v] and parents of [v only], and then
  fit the parameter for the DAG factor of [v] on this data set. *)
  val fit_dag : datumopt Table.t -> G.graph -> t

  (**
    Given a vertex [v], a DAG [g], a parameterization [theta],
    and a data table [df], [impute_v n v g theta df] samples a new column of values
    for [v] and replace the binding of [v] in [df] with this new column.
    In particular,
    + Let [pa_v] be the parents of [v] in [g].
    + let [f] be the Prob/CondProb p(V | PA) of [v] given its parents [pa_v]
    + For each row i,
      + Let [value_pa_i] be the values of [pa_v] on row i.
      + Sample 1 value [v_i] of [v] from [f] evaluated at [value_pa_i].
    + Group the values [v_i] in correct row order, obtain a new column [col_v'].
    + Replace the value [col_v] of the binding of [v] in [df] with [col_v'].
    + Return the new data table.
  *)
  val impute_v : vertex -> G.graph -> t -> datumopt Table.t -> datumopt Table.t

  (**
    [impute_dag df g theta] returns a new data table without missing values.
    The imputation method is {b DAG Factorization (DF) method}:
    + Given an ordering of the vertices, e.g., {%latex: V_1 < V_2 < V_3 %},
    + First sample {%latex: p(V_1)%} to fill in the missing values in the column of [V1].
    + Next, considering all the pairs [(v1, v2)] where [v1] is from column [V1] and
    [v2] is from column [V2]. Due to previous step, [v1] is always a non-missing value
    (either an input value or a sampled value). If [v2] is a missing value, then
    sample a value from {%latex: p(V_2 | V_1 = v1)%} and substitute into [v2].
    + Repeat this process for [V3]: consider any [(v1, v2, v3)], if [v3] is missing,
    then sample from {%latex: p(V_3 | V_1 = v1, V_2 = v2)%}.
    + Finally, return the data table without missing values.
  *)
  val impute_dag : G.graph -> t -> datumopt Table.t -> datumopt Table.t

  (** [sample n g theta] returns a data table with [n] rows sampled from the
  joint {%latex: p_{\theta} %}. This is exactly [impute_dag df g theta] where [df] is
  a data table of length [n] contains only missing data *)
  val sample : int -> G.graph -> t -> datum Table.t

  (** [make_reasonable_true_data statemap g l_Rs p_total p_indi seed n]
  returns a data table with [n] rows, in which the true dgp is sampled using [statemap]
  and [g], and [l_Rs] is the vertex list of the missing indicators. This function
  samples true dgp and true data until obtaning a reasonable data set and return it.
  The total probability of missing is controlled to be [<= p_total].
  Each variable has marginal probability of missing [<= p_indi].
  This prevents the problem to become too hard. *)
  val make_reasonable_true_data :
    data Vmap.t -> G.graph -> vertex list -> float -> float -> int -> int -> datum Table.t

end

module type MAKE_DAG_MODEL = functor
  (Gee : module type of Make_DAG(Vertex))
  -> DAG_MODEL

module Make_DAG_Model : MAKE_DAG_MODEL

(*
TODO
(**
  Signature for the MICE method

  {1 Undirected Graph Model (UG Model)}

  {2 Background}
  An {b UG Model} is a statistical model {!type:STAT_MODEL} subjected to
  additional graphical constraints. Specifically, the input graph {%latex: g%} decides
  the model parameterization {%latex: \theta%} and the parameterization map [pmap].
  
  For the Undirected Graph (UG) {%latex: A - B - C%}:
  - a parameterization is the set of potential functions
  {%latex: \theta = \{\phi(A), \phi(B), \phi(C), \phi(AB), \phi(BC)\} %}.
  - to get the joint distribution, first find the normalization constant
  {%latex: Z_{\theta} = \sum_{ABC} \phi(A) \phi(B) \phi(C) \phi(AB) \phi(BC)%},
  then the joint distribution is
  {%latex: p_{\theta}(ABC)= \phi(A) \phi(B) \phi(C) \phi(AB) \phi(BC) / Z_{\theta}%}.

*)
module type MICE_MODEL = sig

  module G : module type of Make_UG(Vertex)

  (** The type of the UG parameterization *)
  type t

  (** Given a paramterization [theta] and a graph [g], [get_joint theta] returns the
  joint distribution {%latex: p_{\theta}(\mathbb{V})%} over all variables in [g]. *)
  (* val get_joint : G.t -> t -> Joint.t *)

  (* val get_random_params : datum Table.t -> G.t -> t *)

  (** If [df] is a fully observed data table and [g] is an UG,
  [fit_complete_case df g] returns a maximum likelihood estimate of
  the UG parameterization relative to the graph [g]. *)
  val fit_complete_case : datum Table.t -> G.graph -> t

  (** If [df] is a missing data table and [g] is an UG,
  [fit_mice df g] returns an estimate via MICE method of
  the UG parameterization relative to the graph [g]. *)
  val fit_mice : datum Table.t -> G.graph -> t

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

  (** [sample n theta] returns a data table with [n] rows sampled from the
  joint {%latex: p_{\theta} %} *)
  (* val sample : int -> t -> datum Table.t *)

  (**
    [impute_mice df theta] returns a new data table without missing values.
    The imputation method is {b Multiple Imputation via Chain Equation (MICE)}:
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
  val impute_mice : datumopt Table.t -> t -> datum Table.t

end

module type MAKE_MICE_MODEL =
  functor (Gee : module type of Make_UG(Vertex)) -> MICE_MODEL

module Make_MICE_Model : MAKE_MICE_MODEL
*)
(** Probability mass functions over finite categorical spaces.

    {2 Overview}

    Let [X] be a categorical random variable taking values in a finite set
    \(\mathcal{X}\). A probability mass function (PMF) is a function

    {[
      p : \mathcal{X} -> [0, 1]
    ]}

    satisfying the following probability constraints:

    - **Non-negativity:** [p(x) >= 0] for every [x] in [\mathcal{X}].
    - **Normalization:** [sum_x p(x) = 1].

    The value [p(x)] represents the probability that [X = x].
  This module provides an implementation of functions over finite
    categorical spaces, together with operations for constructing,
    manipulating, and sampling from PMFs.

    The implementation uses [Map] from the OCaml standard library.

    The input module [Xx] specifies the type of the categorical variable
    and its ordering. The output module provides operations on functions
    over that type, represented internally as finite maps.

    Note that the underlying map type can represent arbitrary
    real-valued functions, not only PMFs.

    {2 Key functions}

    - [normalize f] normalizes a non-negative function so that its values
      sum to one.
    - [count xlist] counts the occurrences of each value in a list.
    - [fit xlist] constructs the empirical PMF associated with a list
      of observations.
    - [sample n f] generates [n] independent samples from a PMF.
*)

(** Input signature for the [Make] functor as required by [Map.Make]. *)
module type COMPARABLE = sig
  (** [t] is any type that can be compared. *)
  type t

  (** [compare a b] is [-1] if [a] is less than [b],
      [1] if [a] is greater than [b], and [0] otherwise. *)
  val compare : t -> t -> int
end

(** Output signature of the [Make] functor. *)
module type S = sig

  (** Type of the values in the categorical space [\mathcal{X}]. *)
  type x

  (** Type of real-valued functions over [x], represented as finite maps.
      Values [f(x)] for [x] outside the map's support are zero, and these
      binding are not stored.
  *)
  type t

  (** The zero function, mapping every value to [0.0]. *)
  val zero : t

  (** [trim f] returns a function [f'] with all the bindings in [f]
      at [x] where [f(x) > 0.0].
  *)
  val trim : t -> t

  (** [equal f g] return [true] if [f] and [g] have the same support,
      and [f(x) = g(x)] for every [x] in the support. *)
  val equal : t -> t -> bool

  (** [eval x f] returns [f(x)] if [x] is in the support of [f],
      and returns [0.0] if [x] is outside the support of [f].
  *)
  val eval : x -> t -> float

  (**
    [bindings f] returns the bindings of [f] as a list of elements [(x, f(x))].
    Only [x] in the support of [f] are in the list.
    The returned list is sorted in increasing order of keys [x]
    with respect to the ordering [Xx.compare],
    where [Xx] is the argument given to [Make]. 
  *)
  val bindings : t -> (x * float) list

  (** [update x g f] returns a function [f'] that agrees with [f]
      everywhere except possibly at [x], where [f'(x) = g (f(x))].
      If [f'(x) = 0.0], then the binding [(x, f'(x))] is not stored.
  *)
  val update : x -> (float -> float) -> t -> t

  (** [assign x y f] returns a function [f'] that agrees with [f]
      everywhere except at [x], where [f'(x) = y].
      If [f'(x) = 0.0], then the binding [(x, f'(x))] is not stored.
  *)
  val assign : x -> float -> t -> t

  (** [normalize f] returns a new function [g].
      - If [f] is the zero function then so is [g].
      - If [f] is non-negative and not the zero function
      then [g] is the normalized function defined by [g(x) = f(x) / sum_y f(y)].
        If [g(x) = 0.0] for any [x], then the binding [(x, g(x))] is not stored.
      - Otherwise [f] has some negative bindings, then [g = f |> trim |> normalize].
  *)
  val normalize : t -> t

  (**
    Given a list [ls] of [x] values,
    [create_random ls seed] returns a PMF [f] such that the probability
    [f(x) > 0] is a random number in [(0, 1)], for all values in [ls].
  *)
  val create_random : x list -> int -> t

  (**
      - If [xlist] is empty, [count xlist] returns [zero].
      - If [xlist] is non-empty, [count xlist] returns the count function [f],
      i.e., a non-negative function [f] such that [f(x)] is the number of
      occurrences of [x] in [xlist].
      
      Values [x] not appearing in [xlist] have count zero [f(x) = 0.0],
      and then the binding [(x, f(x))] is not stored.
  *)
  val count : x list -> t

  (** [fit xlist] returns the empirical PMF [f] associated with [xlist].
      [f] is exactly [xlist |> count |> normalize].

      Values [x] not appearing in [xlist] have [f(x) = 0.0],
      and then the binding [(x, f(x))] is not stored.
  *)
  val fit : x list -> t

  (** [cdf f] returns the cumulative distribution function (CDF) associated
      with the PMF [f].

      The CDF [F] at [x0] is the total probablility of all values less than or equal to [x0],
      according to the ordering [Xx.compare], where [Xx] is the argument given to [Make],
      {[
        F(x) = \sum_{x <= x0} f(x)
      ]}

      For example, suppose [f] is given by:
      {[
        f(a) = 0.2 ; f(b) = 0.1 ; f(c) = 0.4 ; f(d) = 0.3
      ]}
      Then [cdf f] is given by:
      {[
        F(a) = 0.2 ; F(b) = 0.3 ; F(c) = 0.7 ; F(d) = 1.0
      ]}
  *)
  val cdf : t -> t

  (** If [n] is positive and [normalize f] is not [zero],
      [sample n f] returns a list of [n] independence elements sampled from the PMF [f],
      where every sampled value belongs to the support of [f].
      Otherwise return [[]].
  *)
  val sample : int -> t -> (x option) list
end

module type MAKE = functor (Xx : COMPARABLE) -> S with type x = Xx.t

(** [Make(Xx)] constructs a module implementing functions and PMF
    operations over the categorical space [Xx.t].

    The ordering specified by [Xx.compare] determines the ordering
    used by [bindings], [cdf], and the underlying map representation.
*)
module Make : MAKE
(**
  --------
  OVERVIEW
  --------

  Let X, Y be categorical variables taking values in finite sets XX and YY, resp.
  A conditional probability mass function (CPMF) is an indexed function `p: (XX, YY) -> float`
  such that p(. | x) is a PMF on Y, for each value of x, see [!pmf].
  This is done by a Map.
*)

(**
  This is the input module to functor Make.
*)
module type COMPARABLE = sig
  type t
  (** [t] is any type that can be compared. *)

  val compare : t -> t -> int
  (** [compare a b] is [-1] if [a] is less than [b], [1] if [a] is greater than
      [b], and [0] otherwise. *)
end

(**
  Output signature of the functor Make(Xx)(Yy).
*)
module type S = sig

  type x
  (** Type of the input x in Xx. *)
  type y
  (** Type of the input y in Yy. *)
  type fy
  (** Type of the functions on [y]. *)

  type t
  (** [t] is the type of any function f(y | x)
  defined on Y and indexed by X.*)
  
  type dist = Cdist of t | Dist of fy
  type dataset = Pear of ((x * y) list) | Single of (y list)

  val zero : t
  (** Is the zero function on Y for all x. That is, zero(y|x) = 0 for all y, x *)

  val zero_on_y : fy
  (** Is the zero function on Y *)

  val equalx : fy -> fy -> bool
  (** [equalx f g] return [true] if [f] is the same as [g] and [false] otherwise *)

  val evalx : x -> t -> fy
  (** [evalx xx f] returns the function [f(.|xx)] defined on [y] in the bindings [f].
      If not found then return the [zero] function on [y].
  *)

  val bindings : t -> (x * ((y * float) list)) list
  (** Return the list of all bindings of the given map.
    The returned list is sorted in increasing order of keys with respect to the ordering Ord.compare,
    where Ord is the argument given to Make *)

  val update : x -> y -> (float -> float) -> t -> t
  (**
    [update g x y f] returns a new map [f'] which is similar to [f], but
    the value [z = f(y|x)] is replaced by [g(z)].
  *)

  val assign : x -> y -> float -> t -> t
  (**
    [assign x y z f] returns a new map [f'] which is similar to [f], but
    the value [f'(y|x) = z].
  *)

  val evalxy : x -> y -> t -> float
  (** [evalxy x y f] is the value of f(y | x). *)

  val normalize : t -> t
  (**
    [normalize f] returns the normalized function [f'] of a non-negative function [f].
    That is, for all x, f'(.|x) is the normalized pmf of f(.|x).
  *)

  val get_random_dist : dataset -> dist
  (**
    Given a list [ls] of paired values (or single value),
    [get_random_dist ls] returns a CPMF [f] (or PMF) s.t the probability
    [f(y|x) > 0] (or [f(y) > 0]) is randomized, for all values in [ls].
  *)

  (**
    val cdf : t -> t
    [cdf f] return the cumulative distribution function F(.|x)
    of the CPMF f(.|x), for each value x.
  *)

  val fit : dataset -> dist
  (**
    [fit xylist] returns the cpmf [f] such that [f(y|x)] is the empirical probability
    of finding [y] in all elements of [xylist] with [x].
  *)

  val sample : x list -> dist -> y list
  (** If [n] is positive and [normalize f(x)] is non [zero],
      [sample x n f] returns a list of [n] independence elements sampled from
      the CPMF f(.|x), where every sampled value belongs to the support of f(.|x).
      Otherwise return [[]].
  *)
end

module type MAKE = functor (Xx : COMPARABLE) (Yy : COMPARABLE) -> S with
  type x = Xx.t and
  type y = Yy.t

module Make : MAKE
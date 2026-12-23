module type COMPARABLE = sig
  type t
  val compare : t -> t -> int
end

(**
  Output signature of the functor Make(X).
  This is the module of all conditional maps on comparable YY conditioning on XX.
*)
module type S = sig
  type x
  type y
  type fy
  type t
  val zero : t
  val zero_on_y : fy
  val equalx : fy -> fy -> bool
  val evalx : x -> t -> fy
  val bindings : t -> (x * ((y * float) list)) list
  val update : x -> y -> (float -> float) -> t -> t
  val assign : x -> y -> float -> t -> t
  val evalxy : x -> y -> t -> float
  val normalize : t -> t
  val create_random : x list -> y list -> int -> t
  (* val cdf : t -> t *)
  val fit : (x * y) list -> t
  val sample : x -> int -> t -> (y option) list
end

module type MAKE = functor (Xx : COMPARABLE) (Yy : COMPARABLE) -> S with
  type x = Xx.t and
  type y = Yy.t

module Make : MAKE = functor (Xx : COMPARABLE) (Yy : COMPARABLE) -> struct
  type x = Xx.t
  type y = Yy.t

  module XMap = Map.Make(Xx)
  module YPmf = Pmf.Make(Yy)
  
  type fy = YPmf.t
  type t = YPmf.t XMap.t

  let zero : t = XMap.empty
  let zero_on_y : fy = YPmf.zero

  let equalx f g = YPmf.equal f g

  let evalx (xx : x) (f : t) : fy =
    (**
      [evalx xx f] returns the pmf f(.|xx) in the bindings [f].
      If not found then return the zero function on Y.
    *)
    try XMap.find xx f with Not_found -> zero_on_y

  let bindings (f : t) =
    f |> XMap.bindings
    |> List.map (fun (x, g) -> (x, YPmf.bindings g))

  let update (xx : x) (yy : y) (g : float -> float) (f : t) : t =
    let old_pmf = evalx xx f in
    let new_pmf = YPmf.update yy g old_pmf in
    if equalx new_pmf zero_on_y then
      XMap.remove xx f
      (* Don't store zero value *)
    else
      XMap.add xx new_pmf f

  let assign (xx : x) (yy : y) (z : float) (f : t) : t =
    update xx yy (fun _ -> z) f

  let evalxy (xx : x) (yy : y) (f : t) =
    let pmf = evalx xx f in YPmf.eval yy pmf

  let normalize (f : t) : t =
    XMap.map (fun g -> YPmf.normalize g) f

  let create_random (xls : x list) (yls : y list) (seed : int) : t =
    if (List.is_empty xls) || (List.is_empty yls) then zero
    else
    let states =
      List.map (fun x' -> List.map (fun y' -> (x' , y')) yls) xls
      |> List.flatten
    in
    let seed = Random.init seed |> Random.get_state in
    (* sample [q2;...;qn], and then the probability [p1;...;pn] is determined as
    pi = qi / sum([1;q2;...;qn]) for i>=2, and p1 = 1 / sum([1;q2;...;qn]) *)
    let random_qs : float list =
        QCheck.Gen.generate ~n:((List.length states) - 1) ~rand:seed
        (QCheck.Gen.float_range 2.0 5.0)
    in
    let random_ps = 1.0 :: random_qs
    in
    List.fold_left2 (fun f (x', y') value -> assign x' y' value f)
      zero states random_ps
    |> normalize

  (* let cdf (f : t) : t =
    XMap.map (fun g -> YPmf.cdf g) f *)

  let fit (data : (x * y) list) : t =
    if List.is_empty data then zero else
    let unique_xs =
      data |> List.map (fun (x, _) -> x) |> List.sort_uniq Xx.compare
    and
    fit_some_data (data', f: (x * y) list * t) (xx : x) : (x * y) list * t =
      (**
        fit a part of [data'] that matches [xx] to [f] to get [fitted_f]
        then returning [(remaining_data, fitted_f)]
      *)
      let (matched_data, remaining_data) =
        List.partition (fun (xx', _) -> 0 == (Xx.compare xx' xx)) data'
        (* matched_data has elements of the form (xx, _)
        remaining_data has elements of the form (xx', _) s.t. xx' != xx. *)
      in let extracted_y_data = List.map (fun (xx', yy') -> yy') matched_data
      in (remaining_data, XMap.add xx (YPmf.fit extracted_y_data) f)
    in
      List.fold_left fit_some_data (data, zero) unique_xs
      |> fun (_, fitted_f) -> fitted_f

  let sample (xx : x) (n : int) (f : t) : (y option) list =
    let pmf = evalx xx f in YPmf.sample n pmf

end
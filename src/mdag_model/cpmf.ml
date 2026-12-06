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
  type dist = Cdist of t | Dist of fy
  type dataset = Pear of ((x * y) list) | Single of (y list)
  val zero : t
  val zero_on_y : fy
  val equalx : fy -> fy -> bool
  val evalx : x -> t -> fy
  val bindings : t -> (x * ((y * float) list)) list
  val update : x -> y -> (float -> float) -> t -> t
  val assign : x -> y -> float -> t -> t
  val evalxy : x -> y -> t -> float
  val normalize : t -> t
  (* val cdf : t -> t *)
  val get_random_dist : dataset -> dist
  val fit : dataset -> dist
  val sample : x list -> dist -> y list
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
  type dist = Cdist of t | Dist of fy
  type dataset = Pear of ((x * y) list) | Single of (y list)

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

  (* let cdf (f : t) : t =
    XMap.map (fun g -> YPmf.cdf g) f *)

  let get_random_dist (ls : dataset) : dist =
    match ls with
    | Single states ->
      begin
        if states == [] then Dist zero_on_y else
        let n = List.length states in
        let random_floats : float list =
          QCheck.Gen.generate ~n:n (QCheck.Gen.float_bound_inclusive 1.0)
        in
        List.fold_left2
        (fun f x' value -> YPmf.assign x' value f)
        zero_on_y states random_floats
        |> YPmf.normalize |> fun f -> Dist f
      end
    | Pear states ->
      if states == [] then Cdist zero else
      (* let cartesian_prod = List.map (
        fun x' -> List.map (fun y' -> (x', y')) ly
      ) lx |> List.flatten *)
      let n = List.length states in
      let random_floats : float list =
          QCheck.Gen.generate ~n:n (QCheck.Gen.float_bound_inclusive 1.0)
      in
      List.fold_left2
        (fun f (x', y') value -> assign x' y' value f)
        zero states random_floats
      |> normalize |> fun f -> Cdist f

  let fit (data : dataset) : dist =
    match data with
    | Single data -> Dist (YPmf.fit data)
    | Pear data ->
      if List.length data == 0 then Cdist zero else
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
        |> fun (_, fitted_f) -> Cdist fitted_f

  let sample (d : x list) (f : dist) : y list =
    match f with
    | Dist f -> YPmf.sample (List.length d) f
    | Cdist f ->
        d |> List.map (fun x' -> YPmf.sample 1 (evalx x' f) |> List.hd)
    (* let pmf = evalx xx f in YPmf.sample n pmf *)

end
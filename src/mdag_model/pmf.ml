module type COMPARABLE = sig
  type t
  val compare : t -> t -> int
end

module type S = sig
  type x
  type t
  val zero : t
  val trim : t -> t
  val equal : t -> t -> bool
  val eval : x -> t -> float
  val bindings : t -> (x * float) list
  val update : x -> (float -> float) -> t -> t
  val assign : x -> float -> t -> t
  val normalize : t -> t
  val create_random : x list -> int -> t
  val count : x list -> t
  val fit : x list -> t
  val cdf : t -> t
  val sample : int -> t -> (x option) list
end

module type MAKE = functor (Xx : COMPARABLE) -> S with type x = Xx.t

module Make : MAKE = functor (Xx : COMPARABLE) -> struct
  type x = Xx.t

  module XMap = Map.Make(Xx)
  module FloatMap = Map.Make(Float)

  type t = float XMap.t
  type inv_t = x FloatMap.t

  let zero = XMap.empty

  let discard_zero (f : t) : t =
    XMap.filter (fun x y -> not @@ Float.equal y 0.0) f
  
  let trim (f : t) : t=
    XMap.filter (fun x y -> (Float.compare y 0.0) > 0) f

  let equal (f : t) (g : t) : bool =
    XMap.equal Float.equal (discard_zero f) (discard_zero g)

  let eval x (f : t) =
    try XMap.find x f with Not_found -> 0.0

  let bindings (f : t) = discard_zero f |> XMap.bindings

  let update (xx : x) (g : float -> float) (f : t) =
    let y = try XMap.find xx f with Not_found -> 0.0 in
    XMap.add xx (g y) f |> discard_zero 
  
  let assign (xx : x) (y : float) (f : t) =
    update xx (fun _ -> y) f

  let normalize (f : t) =
    let f' = trim f in
    (* Non-negativity *)
    if equal f' zero then zero
    else
      let norm = XMap.fold (fun x y acc -> y +. acc) f' 0.0 in
      (* Normalizing constraint *)
      XMap.map (fun y -> y /. norm) f'

  let create_random (ls : x list) (seed : int) : t =
    let n = List.length ls in
    if n == 0 then zero else
    (* sample [q2;...;qn], and then the probability [p1;...;pn] is determined as
    pi = qi / sum([1;q2;...;qn]) for i>=2, and p1 = 1 / sum([1;q2;...;qn]) *)
    let seed = Random.init seed |> Random.get_state in
    let random_qs : float list =
        QCheck.Gen.generate ~n:(n-1) ~rand:seed (QCheck.Gen.float_range 2.0 5.0)
    in
    let random_ps = 1.0 :: random_qs in
    List.fold_left2 (fun f xx value -> assign xx value f) zero ls random_ps
    |> normalize

  let count xlist =
    let add_one_count (acc : t) (xx : x) : t =
      update xx (fun current_count -> current_count +. 1.0) acc
    in
    xlist |> List.fold_left add_one_count zero

  let fit xlist =
    count xlist |> normalize

  let cdf (f : t) : t =
    (* Return the cumulative distribution function of the PMF f.
      Example: pmf f(x) is the map:
        - f(a) = 0.2, f(b) = 0.1, f(c) = 0.4, f(d) = 0.3
      Then the cdf of f is the map:
        - F(a) = 0.2, F(b) = 0.3, F(c) = 0.7, F(d) = 1.0
    *)
    let accummulator acc (x, fx) =
      match acc with
      | [] -> (x, fx) :: []
      | (hd_x, hd_fx) :: tl -> (x, fx +. hd_fx) :: acc
    in
    List.fold_left accummulator [] (bindings f)
    |> XMap.of_list

  let inverse (m : t) : inv_t =
    (* Given a map [m] turning key [x] to value [y],
       output the inverse map turning [y] to [x]. The map m is assumed to be injective. *)
    m |> bindings |> List.map (fun (x, y) -> (y, x)) |> FloatMap.of_list

  let sample (n : int) (f : t) : (x option) list =
    let f = normalize f in
    if (equal f zero) || (n <= 0) then
      Iarray.init n (fun _ -> None) |> Iarray.to_list (* nothing to sample *)
    else                                  (* none-zero f and positive n *)
      let inverse_cdf : inv_t = f |> cdf |> inverse in
      let inverse_cdf_support : float list =
        (* List of keys of [inverse_cdf], sorted in increasing order. *)
        inverse_cdf |> FloatMap.bindings |> List.map (fun (x, _) -> x)
      in
      (* Given a float [x] and a list of floats [l] with increasing order,
      return the minimum element [k] in [l] such that [x <= k]. If no such [k] exists,
      return the smallest float number *)
      let minimum_larger (x : float) (l : float list) : float =
        let largers = List.filter (fun k -> x <= k) l in
        if (List.length largers) == 0 then -. max_float else List.hd largers
      in
      let sample_once (ff : float) : x option =
        (* Given a float [ff], sample one [x] from the inverse CDF,
        meaning returning the minimum [x] such that [ff <= CDF(x)] *)
        try Some (FloatMap.find (minimum_larger ff inverse_cdf_support) inverse_cdf)
        with Not_found -> None
      and random_floats : float list =
        QCheck.Gen.generate ~n:n (QCheck.Gen.float_bound_inclusive 1.0)
      in
      random_floats |> List.map (fun x -> sample_once x)

end
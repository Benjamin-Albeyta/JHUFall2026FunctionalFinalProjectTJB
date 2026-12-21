exception Invalid_input

type datum =
  | IntCell of int
  | StringCell of string
  | BoolCell of bool
  | FloatCell of float
  [@@deriving eq, ord] 
type data = datum iarray
type datumopt = datum option
type dataopt = datumopt iarray

let missing_symb = StringCell "NA"

let datumopt_to_datum (x : datum option) : datum =
  match x with
  | Some x -> x
  | None -> missing_symb

module type DATUM = sig
  type t = datum
  val to_string : t -> string
  val compare : t -> t -> int
  val hash : t -> int
  val equal : t -> t -> bool
end

module Datum : (DATUM with type t = datum) = struct
  type t = datum [@@deriving eq, ord]
  let to_string (x : t) : string =
    match x with
    | IntCell x -> string_of_int x
    | StringCell x -> x
    | BoolCell x -> string_of_bool x
    | FloatCell x -> string_of_float x
  let hash x = Hashtbl.hash (to_string x)
end

module type DATA = sig
  type d
  type t = d iarray

  val equal : t -> t -> bool
  val compare : t -> t -> int

  val cartesian_prod : 'a iarray -> 'a iarray iarray -> 'a iarray iarray
  val cols_to_rows : 'a iarray iarray -> 'a iarray iarray
  val booslice : 'a iarray -> bool list -> 'a iarray
  val substitute : bool iarray -> 'a iarray -> 'a iarray -> 'a iarray
  (* val unwrap_opt_2darray : 'a -> ('a option) iarray iarray -> 'a iarray iarray *)
  val arange : int -> int list
  val unique : ('a -> 'a -> int) -> 'a iarray -> 'a iarray
end

module type MAKE_DATA = functor (Datum : DATUM) -> DATA
  with type d = datum and type t = data

module Make_Data : MAKE_DATA = functor (Datum : DATUM) -> struct
  type d = datum
  type t = d iarray

  let equal (a : t) (b : t) : bool = Iarray.equal Datum.equal a b
  let compare (a : t) (b : t) : int = Iarray.compare Datum.compare a b

  let cartesian_prod (lb : 'a iarray) (lla : 'a iarray iarray) : 'a iarray iarray =
    (* if ((Iarray.length lb) == 0) || ((Iarray.length lla) == 0) then
      raise Invalid_input
    else *)
      lla |> Iarray.to_list |> List.map    (* for each iarray element of lla *)
        (fun la -> Iarray.map (fun b -> Iarray.append (Iarray.of_list [b]) la) lb)
      |> Iarray.concat

  let cols_to_rows (column_iarr : 'a iarray iarray) : 'a iarray iarray =
    let nrows =
      if Iarray.length column_iarr = 0 then 0
      else Iarray.length (Iarray.get column_iarr 0)
    in
    Iarray.init nrows 
      (fun i -> Iarray.map 
        (fun col -> Iarray.get col i) column_iarr)

  let booslice (arr : 'a iarray) (mask : bool list) : 'a iarray =
    List.filteri (fun i _ -> List.nth mask i) (Iarray.to_list arr)
    |> Iarray.of_list 
  
  let substitute (mask : bool iarray) (iarr : 'a iarray) (sub : 'a iarray) : 'a iarray =
    if (Iarray.length iarr) <> (Iarray.length mask) then
      raise Invalid_input (* Iarray.of_list []   error *)
    else
      let module SecretIntMap = Map.Make(Int) in
      let ls_map = SecretIntMap.of_seq (Iarray.to_seqi iarr) 
      and mask_map = SecretIntMap.of_seq (Iarray.to_seqi mask) in
      let replaced_ids = mask_map |> SecretIntMap.filter (fun id boo -> boo)
        |> SecretIntMap.to_seq |> Seq.map fst |> Iarray.of_seq in
      let sub_map =
        SecretIntMap.of_seq (Iarray.to_seq(Iarray.combine replaced_ids sub))
      in
      SecretIntMap.union (fun _ _ s -> Some s) ls_map sub_map
      |> SecretIntMap.to_seq |> Seq.map snd |> Iarray.of_seq
  
  (* let unwrap_opt_2darray (error : 'a) (lls : ('a option) iarray iarray)
  : 'a iarray iarray =
    lls
    |> Iarray.map (fun r ->
        r |> Iarray.map (fun a_opt -> match a_opt with Some a -> a | None -> error)) *)

  let arange (n : int) =
    let rec arange' (m : int) (l : int list) =
      if m == 0 then l else arange' (m-1) (m :: l)
    in arange' n []

  let unique (compare : 'a -> 'a -> int) (arr : 'a iarray) : 'a iarray =
    arr |> Iarray.to_list |> List.sort_uniq compare |> Iarray.of_list

end
  
(* type t = datum option *)
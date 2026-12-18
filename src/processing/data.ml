(** Cell types *)
type datum =
  | IntCell of int
  | StringCell of string
  | BoolCell of bool
  | FloatCell of float
  
type t = datum option
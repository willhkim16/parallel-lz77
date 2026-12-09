datatype factor = Lit of Word8.word | Copy of int * int

val abracadabra =
  [ Lit 0wx61 (* a *)
  , Lit 0wx62 (* b *)
  , Lit 0wx72 (* r *)
  , Copy (1, 3) (* a, from 3 back *)
  , Lit 0wx63 (* c *)
  , Copy (1, 5) (* a, from 5 back *)
  , Lit 0wx64 (* d *)
  , Copy (4, 7) (* abra, from 7 back *)
  ]

fun get_length (factors: factor Seq.t) : int =
  let
    val factor_count = Seq.length factors
    fun len (Lit _) = 1
      | len (Copy (n, _)) = n
  in
    SeqBasis.reduce 1000 op+ 0 (0, factor_count) (fn i =>
      len (Seq.nth factors i))
  end


fun decode (factors: factor Seq.t) : Word8Vector.vector =
  let
    val count = Seq.length factors
    val out = Word8Array.array (get_length factors, 0w0)

    fun walk (i, pos) =
      if i = count then
        ()
      else
        case Seq.nth factors i of
          Lit b => (Word8Array.update (out, pos, b); walk (i + 1, pos + 1))
        | Copy (n, d) =>
            ( Util.for (0, n) (fn k =>
                Word8Array.update (out, pos + k, Word8Array.sub
                  (out, pos + k - d)))
            ; walk (i + 1, pos + n)
            )
  in
    walk (0, 0);
    Word8Array.vector out
  end

fun match_length_helper (input: Word8Vector.vector) (i: int) (j: int)
  (match_length: int) : int =
  if
    (i < (Word8Vector.length input)) andalso (j < (Word8Vector.length input))
    andalso (Word8Vector.sub (input, i) = Word8Vector.sub (input, j))
  then match_length_helper input (i + 1) (j + 1) (match_length + 1)
  else match_length

fun match_length (input: Word8Vector.vector) (i: int) (j: int) : int =
  match_length_helper input i j 0

fun best_match_helper (input: Word8Vector.vector) (i: int) (index: int)
  (best_match_length: int) (best_match_pos: int) : (int * int) =
  let
    val new_match_length = match_length input i index
  in
    if not (index < i) then
      (best_match_length, best_match_pos)
    else if (new_match_length > best_match_length) then
      (best_match_helper input i (index + 1) new_match_length index)
    else
      (best_match_helper input i (index + 1) best_match_length best_match_pos)
  end

fun best_match (input: Word8Vector.vector) (i: int) : (int * int) =
  best_match_helper input i 0 0 0

fun factorize_helper (input: Word8Vector.vector) (index: int)
  (factors: factor list) : factor list =
  let
    val input_length = Word8Vector.length input
    val (len, pos) = best_match input index
  in
    if (index < input_length) then
      if len = 0 then
        factorize_helper input (index + 1)
          (Lit (Word8Vector.sub (input, index)) :: factors)
      else
        factorize_helper input (index + len)
          (Copy (len, index - pos) :: factors)
    else
      List.rev factors
  end

fun factorize (input: Word8Vector.vector) : factor list =
  factorize_helper input 0 []

(* TODO: nearest smaller values. For each row of a sequence of ints, find the
 * nearest row above it that holds a smaller value, and the nearest row below
 * it that does. One pass down and one pass up, each touching a row a constant
 * number of times. Check it on abracadabra's suffix array:
 * 10 7 0 3 5 8 1 4 6 9 2 *)
fun nearest_smaller_value_helper (dir: int) (rows: int Seq.t) (rows_pos: int)
  (stack: int list) (result: int list) : int Seq.t =
  if rows_pos < Seq.length rows andalso rows_pos >= 0 then
    let
      val current_row_val = Seq.nth rows rows_pos
    in
      case stack of
        [] =>
          nearest_smaller_value_helper dir rows (rows_pos + dir)
            (current_row_val :: stack) (~1 :: result)
      | top :: rest =>
          if top > current_row_val then
            nearest_smaller_value_helper dir rows rows_pos rest result
          else
            nearest_smaller_value_helper dir rows (rows_pos + dir)
              (current_row_val :: stack) (top :: result)
    end
  else if dir = 1 then
    Seq.fromList (List.rev result)
  else
    Seq.fromList result


fun nearest_smaller_value (rows: int Seq.t) : (int Seq.t * int Seq.t) =
  let
    val above = nearest_smaller_value_helper 1 rows 0 [] []
    val below = nearest_smaller_value_helper ~1 rows (Seq.length rows - 1) [] []
  in
    (above, below)
  end

fun factor_to_string (Lit b) =
      "Lit " ^ String.str (Byte.byteToChar b)
  | factor_to_string (Copy (len, dist)) =
      "Copy (" ^ Int.toString len ^ ", " ^ Int.toString dist ^ ")"

fun print_factors (factors: factor list) : unit =
  print (String.concatWith "\n" (List.map factor_to_string factors) ^ "\n")

fun roundtrip (s: string) : unit =
  let
    val v = Byte.stringToBytes s
    val fs = factorize v
    val ds = decode (Seq.fromList fs)
  in
    print
      (s ^ ": " ^ (if Byte.bytesToString ds = s then "ok" else "MISMATCH")
       ^ "\n")
  end

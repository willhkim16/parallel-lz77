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
    val num_factors = Seq.length factors
    fun len (Lit _) = 1
      | len (Copy (n, _)) = n
  in
    SeqBasis.reduce 1000 op+ 0 (0, num_factors) (fn i =>
      len (Seq.nth factors i))
  end

fun decode (factors: factor Seq.t) : Word8Vector.vector =
  let
    val num_factors = Seq.length factors
    val out = Word8Array.array (get_length factors, 0w0)

    fun walk (i, pos) =
      if i = num_factors then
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

fun longest_match_brute_helper (input: Word8Vector.vector) (i: int) (index: int)
  (best_match_length: int) (best_match_pos: int) : (int * int) =
  let
    val new_match_length = match_length input i index
  in
    if not (index < i) then
      (best_match_length, best_match_pos)
    else if (new_match_length > best_match_length) then
      (longest_match_brute_helper input i (index + 1) new_match_length index)
    else
      (longest_match_brute_helper input i (index + 1) best_match_length best_match_pos)
  end

fun longest_match_brute (input: Word8Vector.vector) (i: int) : (int * int) =
  longest_match_brute_helper input i 0 0 0

fun factorize_brute_helper (input: Word8Vector.vector) (index: int)
  (factors: factor list) : factor list =
  let
    val input_length = Word8Vector.length input
    val (len, pos) = longest_match_brute input index
  in
    if (index < input_length) then
      if len = 0 then
        factorize_brute_helper input (index + 1)
          (Lit (Word8Vector.sub (input, index)) :: factors)
      else
        factorize_brute_helper input (index + len)
          (Copy (len, index - pos) :: factors)
    else
      List.rev factors
  end

fun factorize_brute (input: Word8Vector.vector) : factor list =
  factorize_brute_helper input 0 []

fun nearest_smaller_values_helper (dir: int) (rows: int Seq.t) (rows_pos: int)
  (stack: int list) (result: int list) : int Seq.t =
  if rows_pos < Seq.length rows andalso rows_pos >= 0 then
    let
      val current_row_val = Seq.nth rows rows_pos
    in
      case stack of
        [] =>
          nearest_smaller_values_helper dir rows (rows_pos + dir)
            (current_row_val :: stack) (~1 :: result)
      | top :: rest =>
          if top > current_row_val then
            nearest_smaller_values_helper dir rows rows_pos rest result
          else
            nearest_smaller_values_helper dir rows (rows_pos + dir)
              (current_row_val :: stack) (top :: result)
    end
  else if dir = 1 then
    Seq.fromList (List.rev result)
  else
    Seq.fromList result

fun nearest_smaller_values (rows: int Seq.t) : (int Seq.t * int Seq.t) =
  let
    val above = nearest_smaller_values_helper 1 rows 0 [] []
    val below =
      nearest_smaller_values_helper ~1 rows (Seq.length rows - 1) [] []
  in
    (above, below)
  end

fun sort_candidates_by_position (sa: int Seq.t) (c: int Seq.t * int Seq.t) :
  (int * int) Seq.t =
  let
    val num_rows = Seq.length sa
    val sc = Array.array (num_rows, (~1, ~1))
    val (above, below) = c
  in
    ( Util.for (0, num_rows) (fn i =>
        Array.update (sc, Seq.nth sa i, (Seq.nth above i, Seq.nth below i)))
    ; ArraySlice.full sc
    )
  end

fun factorize_seq (input: Word8Vector.vector) : factor Seq.t =
  let
    val sa = Stage.run "suffix array" (fn () =>
      SuffixArray.make (Byte.bytesToString input))
    val sc = Stage.run "nearest smaller values" (fn () =>
      sort_candidates_by_position sa (nearest_smaller_values sa))
    val input_length = Word8Vector.length input
    fun loop (i: int) (acc: factor list) : factor Seq.t =
      if i < input_length then
        let
          val (a, b) = Seq.nth sc i
          val a_length = if a >= 0 then match_length input i a else ~1
          val b_length = if b >= 0 then match_length input i b else ~1
          val (length, pos) =
            if a_length > b_length then (a_length, a) else (b_length, b)
        in
          if length > 0 then loop (i + length) (Copy (length, i - pos) :: acc)
          else loop (i + 1) (Lit (Word8Vector.sub (input, i)) :: acc)
        end
      else
        Seq.fromList (List.rev acc)
  in
    Stage.run "match and parse" (fn () => loop 0 [])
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
    val fs = factorize_brute v
    val ds = decode (Seq.fromList fs)
  in
    print
      (s ^ ": " ^ (if Byte.bytesToString ds = s then "ok" else "MISMATCH")
       ^ "\n")
  end

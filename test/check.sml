(* Helpers for the checks: compare an answer with the expected one, and on the first
 * difference say which input and which position, then stop with a failing exit status. *)
structure Check =
struct

  fun fail (lines: string list) =
    ( print ("\nFAIL\n" ^ String.concat (List.map (fn l => "  " ^ l ^ "\n") lines))
    ; OS.Process.exit OS.Process.failure
    )

  fun show_int x = if x = ~1 then "none" else Int.toString x

  fun show_ints (xs: int Seq.t) =
    let
      val n = Seq.length xs
      val k = Int.min (n, 30)
      val body = String.concatWith " " (List.tabulate (k, fn i => show_int (Seq.nth xs i)))
    in
      body ^ (if n > k then " ... (" ^ Int.toString n ^ " in all)" else "")
    end

  fun show_text (s: string) =
    let
      val n = String.size s
      val k = Int.min (n, 48)
    in
      "\"" ^ String.toString (String.substring (s, 0, k)) ^ "\""
      ^ (if n > k then " ... (" ^ Int.toString n ^ " bytes)" else "")
    end

  (* The first index where two sequences differ. A missing element counts as a difference. *)
  fun first_diff (a: int Seq.t, b: int Seq.t) =
    let
      val na = Seq.length a
      val nb = Seq.length b
      val m = Int.min (na, nb)
      fun loop i =
        if i >= m then (if na = nb then NONE else SOME m)
        else if Seq.nth a i <> Seq.nth b i then SOME i
        else loop (i + 1)
    in
      loop 0
    end

  fun at (s: int Seq.t) i =
    if i < Seq.length s then show_int (Seq.nth s i)
    else "nothing (it has only " ^ Int.toString (Seq.length s) ^ " entries)"

  (* `what` names the answer ("above"), `unit` names its index ("row"). *)
  fun same_ints {check: string, input: string, what: string, unit: string}
      (expected: int Seq.t) (got: int Seq.t) =
    case first_diff (expected, got) of
      NONE => ()
    | SOME i =>
        fail
          [ check
          , "input: " ^ input
          , what ^ ", " ^ unit ^ " " ^ Int.toString i ^ ": expected " ^ at expected i ^ ", got "
            ^ at got i
          , "expected: " ^ show_ints expected
          , "got:      " ^ show_ints got
          ]

  (* A factor sequence as (start, length) pairs; length 0 is a literal. *)
  fun shape (fs: factor Seq.t) : (int * int) list =
    let
      val m = Seq.length fs
      fun loop (i, pos, acc) =
        if i = m then List.rev acc
        else
          case Seq.nth fs i of
            Lit _ => loop (i + 1, pos + 1, (pos, 0) :: acc)
          | Copy (len, _) => loop (i + 1, pos + len, (pos, len) :: acc)
    in
      loop (0, 0, [])
    end

  fun show_factor (pos, len) =
    (if len = 0 then "a literal" else "a copy of length " ^ Int.toString len) ^ " at position "
    ^ Int.toString pos

  (* Same kinds and lengths, in the same order. Distances are checked by the roundtrip. *)
  fun same_factors {check: string, input: string} (expected: (int * int) list) (fs: factor Seq.t) =
    let
      fun loop (k, [], []) = ()
        | loop (k, e :: _, []) =
            fail
              [ check
              , "input: " ^ input
              , "factor " ^ Int.toString k ^ ": expected " ^ show_factor e
                ^ ", but the output ends after " ^ Int.toString k ^ " factors"
              ]
        | loop (k, [], g :: _) =
            fail
              [ check
              , "input: " ^ input
              , "factor " ^ Int.toString k ^ ": expected the output to end, got " ^ show_factor g
              ]
        | loop (k, e :: es, g :: gs) =
            if e = g then loop (k + 1, es, gs)
            else
              fail
                [ check
                , "input: " ^ input
                , "factor " ^ Int.toString k ^ ": expected " ^ show_factor e ^ ", got "
                  ^ show_factor g
                ]
    in
      loop (0, expected, shape fs)
    end

  (* Decode the factors and compare with the text, byte for byte. *)
  fun roundtrip {check: string, input: string} (text: string) (fs: factor Seq.t) =
    let
      val out = Byte.bytesToString (decode fs)
        handle e =>
          fail
            [ check
            , "input: " ^ input
            , "decoding the factors raised " ^ General.exnName e
              ^ " (Subscript here means a copy's distance reaches back before the start of the text)"
            ]
      val n = String.size text
      val m = String.size out
      fun loop i =
        if i >= Int.min (n, m) then
          (if n = m then ()
           else
             fail
               [ check
               , "input: " ^ input
               , "the factors decode to " ^ Int.toString m ^ " bytes; the input has "
                 ^ Int.toString n
               ])
        else if String.sub (text, i) <> String.sub (out, i) then
          fail
            [ check
            , "input: " ^ input
            , "the factors decode to a different text: first wrong byte at position "
              ^ Int.toString i
            ]
        else loop (i + 1)
    in
      loop 0
    end

  (* Every claimed match start must be earlier and must really match for that length. *)
  fun valid_starts {check: string, input: string} (text: string) (lens: int Seq.t, srcs: int Seq.t) =
    let
      val n = String.size text
      fun matches (i, s, len) =
        let fun loop k = k >= len orelse (i + k < n andalso String.sub (text, i + k) = String.sub (text, s + k) andalso loop (k + 1))
        in loop 0
        end
      fun loop i =
        if i >= n then ()
        else
          let
            val len = Seq.nth lens i
            val s = if i < Seq.length srcs then Seq.nth srcs i else ~1
          in
            if len = 0 orelse (0 <= s andalso s < i andalso matches (i, s, len)) then loop (i + 1)
            else
              fail
                [ check
                , "input: " ^ input
                , "position " ^ Int.toString i ^ ": the length " ^ Int.toString len
                  ^ " is right, but the start " ^ show_int s
                  ^ " is not an earlier position that matches for that length"
                ]
          end
    in
      if Seq.length srcs <> n then
        fail
          [ check
          , "input: " ^ input
          , "expected one start per position (" ^ Int.toString n ^ "), got "
            ^ Int.toString (Seq.length srcs)
          ]
      else loop 0
    end

  (* A small repeatable pseudo-random generator, so the larger inputs are the same every run. *)
  fun rng (seed: int) =
    let
      val state = ref (Word64.fromInt seed)
    in
      fn (bound: int) =>
        ( state := Word64.+ (Word64.* (!state, 0w6364136223846793005), 0w1442695040888963407)
        ; Word64.toInt (Word64.>> (!state, 0w33)) mod bound
        )
    end

  (* 0 .. n-1 in a repeatable shuffled order. *)
  fun shuffled (seed: int) (n: int) : int Seq.t =
    let
      val a = Array.tabulate (n, fn i => i)
      val next = rng seed
      fun loop i =
        if i <= 0 then ()
        else
          let
            val j = next (i + 1)
            val t = Array.sub (a, i)
          in
            Array.update (a, i, Array.sub (a, j));
            Array.update (a, j, t);
            loop (i - 1)
          end
    in
      loop (n - 1);
      Seq.tabulate (fn i => Array.sub (a, i)) n
    end

end

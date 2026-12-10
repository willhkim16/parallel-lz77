(* build/check NAME runs one check and exits with a failing status on the first wrong answer.
 *
 *   sa  nsv  seq  nsv-par  match  match-blocks  walk  jump  sample  all
 *
 * The functions under test are the ones bound in connect.sml. Expected answers are in
 * expected.sml. *)

(* The factorizers print a line per timed stage; the checks do not need them. *)
val () = Stage.quiet := true

type text_case =
  { name: string
  , text: string
  , sa: int list
  , lens: int list
  , srcs: int list
  , factors: (int * int) list
  }

fun say s = print (s ^ "\n")

fun pass (check, what) = say ("PASS  " ^ check ^ ": " ^ what)

(* Call a function under test on one input. If it raises, name the input. *)
fun apply {check: string, input: string} f x =
  f x
  handle
    Connect.NotConnected name => raise Connect.NotConnected name
  | e => Check.fail [check, "input: " ^ input, "raised " ^ General.exnName e]

fun describe (c: text_case) = #name c ^ ": " ^ Check.show_text (#text c)

val texts: text_case list = Expected.texts
fun count xs = Int.toString (List.length xs)

(* ---------- nearest smaller values ---------- *)

fun check_nsv (check, f) =
  let
    fun one {name, vals, above, below} =
      let
        val vals = Seq.fromList vals
        val input = name ^ ": " ^ Check.show_ints vals
        val (a, b) = apply {check = check, input = input} f vals
      in
        Check.same_ints
          {check = check, input = input, what = "nearest smaller value above", unit = "row"}
          (Seq.fromList above) a;
        Check.same_ints
          {check = check, input = input, what = "nearest smaller value below", unit = "row"}
          (Seq.fromList below) b
      end
  in
    List.app one Expected.nsv
  end

fun nsv () =
  let val check = "nearest smaller values"
  in check_nsv (check, Connect.nearest_smaller); pass (check, count Expected.nsv ^ " inputs")
  end

fun nsv_par () =
  let
    val check = "nearest smaller values, without the chain"
    val () = check_nsv (check, Connect.nearest_smaller_par)
    fun one (seed, n) =
      let
        val vals = Check.shuffled seed n
        val input = "0 to " ^ Int.toString (n - 1) ^ ", shuffled: " ^ Check.show_ints vals
        val (ea, eb) = Connect.nearest_smaller vals
        val (a, b) = apply {check = check, input = input} Connect.nearest_smaller_par vals
      in
        Check.same_ints
          {check = check, input = input, what = "above (expected = nearest_smaller's answer)", unit = "row"}
          ea a;
        Check.same_ints
          {check = check, input = input, what = "below (expected = nearest_smaller's answer)", unit = "row"}
          eb b
      end
    val large =
      (List.app one [(1, 1000), (2, 65536), (3, 100000), (4, 1000003)]; ", and 4 large shuffles against nearest_smaller")
      handle Connect.NotConnected "nearest_smaller" =>
        " (large shuffles skipped: nearest_smaller is not connected)"
  in
    pass (check, count Expected.nsv ^ " inputs" ^ large)
  end

(* ---------- the suffix array ---------- *)

(* Positions sorted by comparing whole suffixes: slow and plain, for small inputs only. *)
fun plain_suffix_sort (s: string) : int Seq.t =
  let
    fun less (i, j) =
      String.compare (String.extract (s, i, NONE), String.extract (s, j, NONE)) = LESS
    fun insert (x, []) = [x]
      | insert (x, y :: ys) = if less (x, y) then x :: y :: ys else y :: insert (x, ys)
  in
    Seq.fromList (List.foldl insert [] (List.tabulate (String.size s, fn i => i)))
  end

fun sa () =
  let
    val check = "suffix array"
    fun one (c: text_case) =
      Check.same_ints {check = check, input = describe c, what = "suffix array", unit = "row"}
        (Seq.fromList (#sa c))
        (apply {check = check, input = describe c} Connect.suffix_array (#text c))
    val next = Check.rng 7
    fun random_text () =
      let
        val alphabet = List.nth ([1, 2, 4, 256], next 4)
        val n = next 50
        val zeros = if next 3 = 0 then next 6 else 0
      in
        CharVector.tabulate (n + zeros, fn i => if i >= n then Char.chr 0 else Char.chr (next alphabet))
      end
    fun random k =
      if k = 0 then ()
      else
        let
          val s = random_text ()
          val input = "random bytes: " ^ Check.show_text s
        in
          Check.same_ints
            {check = check, input = input, what = "suffix array (expected = a plain sort)", unit = "row"}
            (plain_suffix_sort s) (apply {check = check, input = input} Connect.suffix_array s);
          random (k - 1)
        end
  in
    List.app one texts;
    random 400;
    pass (check, count texts ^ " texts, and 400 random inputs against a plain sort")
  end

(* ---------- factorizers ---------- *)

fun check_factors (check, f: Word8Vector.vector -> factor Seq.t) =
  List.app
    (fn (c: text_case) =>
       let
         val input = describe c
         val fs = apply {check = check, input = input} f (Byte.stringToBytes (#text c))
       in
         Check.same_factors {check = check, input = input} (#factors c) fs;
         Check.roundtrip {check = check, input = input} (#text c) fs
       end) texts

fun seq () =
  let val check = "the sequential factorizer"
  in check_factors (check, Connect.factorize_seq); pass (check, count texts ^ " texts")
  end

(* ---------- the longest earlier match at every position ---------- *)

(* Repeatable larger texts: short words, then a long run, then a few more words. *)
fun big_text (seed: int) (n: int) : string =
  let
    val next = Check.rng seed
    val words = Vector.fromList ["the ", "cat ", "sat ", "on ", "a ", "mat ", "dog ", "ran ", "far ", "away "]
    fun grow (acc, len) =
      if len >= n then String.concat (List.rev acc)
      else
        let val w = if next 40 = 0 then CharVector.tabulate (200, fn _ => #"a") else Vector.sub (words, next 10)
        in grow (w :: acc, len + String.size w)
        end
  in
    String.substring (grow ([], 0), 0, n)
  end

fun check_match (check, f: Word8Vector.vector -> int Seq.t * int Seq.t) =
  List.app
    (fn (c: text_case) =>
       let
         val input = describe c
         val (lens, srcs) = apply {check = check, input = input} f (Byte.stringToBytes (#text c))
       in
         Check.same_ints {check = check, input = input, what = "longest earlier match", unit = "position"}
           (Seq.fromList (#lens c)) lens;
         Check.valid_starts {check = check, input = input} (#text c) (lens, srcs)
       end) texts

fun match () =
  let val check = "longest earlier match at every position"
  in check_match (check, Connect.longest_match); pass (check, count texts ^ " texts")
  end

fun match_blocks () =
  let
    val check = "longest earlier match, in blocks"
    val sizes = [1, 2, 3, 7, 64, 1000000]
    val () =
      List.app
        (fn b => check_match (check ^ " (block size " ^ Int.toString b ^ ")", Connect.longest_match_blocks b))
        sizes
    (* long runs, where a block boundary falls inside a long match *)
    fun run (name, text, known) b =
      let
        val chk = check ^ " (block size " ^ Int.toString b ^ ")"
        val input = name ^ ": " ^ Check.show_text text
        val (lens, srcs) = apply {check = chk, input = input} (Connect.longest_match_blocks b) (Byte.stringToBytes text)
      in
        Check.same_ints {check = chk, input = input, what = "longest earlier match", unit = "position"}
          (Seq.tabulate known (String.size text)) lens;
        Check.valid_starts {check = chk, input = input} text (lens, srcs)
      end
    val n = 5000
    val aaa = ("5000 copies of a", CharVector.tabulate (n, fn _ => #"a"), fn i => if i = 0 then 0 else n - i)
    val abab = ("ab repeated 2500 times", CharVector.tabulate (n, fn i => if i mod 2 = 0 then #"a" else #"b"), fn i => if i < 2 then 0 else n - i)
    val () = List.app (fn b => (run aaa b; run abab b)) [1, 7, 250, 4999, 5000, 100000]
    (* a larger text, against longest_match *)
    fun against b =
      let
        val chk = check ^ " (block size " ^ Int.toString b ^ ")"
        val text = big_text 11 60000
        val input = "60000 bytes of short words and long runs: " ^ Check.show_text text
        val (elens, _) = Connect.longest_match (Byte.stringToBytes text)
        val (lens, srcs) = apply {check = chk, input = input} (Connect.longest_match_blocks b) (Byte.stringToBytes text)
      in
        Check.same_ints
          {check = chk, input = input, what = "longest earlier match (expected = longest_match's answer)", unit = "position"}
          elens lens;
        Check.valid_starts {check = chk, input = input} text (lens, srcs)
      end
    val large =
      (List.app against [97, 1024]; ", and a 60000-byte text against longest_match")
      handle Connect.NotConnected "longest_match" => " (larger text skipped: longest_match is not connected)"
  in
    pass (check, count texts ^ " texts at " ^ count sizes ^ " block sizes, two long runs" ^ large)
  end

(* ---------- from match lengths to factors ---------- *)

type parse = Word8Vector.vector * int Seq.t * int Seq.t -> factor Seq.t

fun check_parse (check, f: parse) =
  List.app
    (fn (c: text_case) =>
       let
         val input = describe c
         val fs =
           apply {check = check, input = input} f
             (Byte.stringToBytes (#text c), Seq.fromList (#lens c), Seq.fromList (#srcs c))
       in
         Check.same_factors {check = check, input = input} (#factors c) fs;
         Check.roundtrip {check = check, input = input} (#text c) fs
       end) texts

(* A larger text: the parse under test against parse_walk, both fed by longest_match. *)
fun against_walk (check, f: parse) =
  ( List.app
      (fn (seed, n) =>
         let
           val text = big_text seed n
           val input = Int.toString n ^ " bytes of short words and long runs: " ^ Check.show_text text
           val bytes = Byte.stringToBytes text
           val (lens, srcs) = Connect.longest_match bytes
           val expected = Check.shape (Connect.parse_walk (bytes, lens, srcs))
           val fs = apply {check = check, input = input} f (bytes, lens, srcs)
         in
           Check.same_factors {check = check ^ " (expected = parse_walk's answer)", input = input} expected fs;
           Check.roundtrip {check = check, input = input} text fs
         end) [(21, 60000), (22, 200000)]
  ; ", and two larger texts against parse_walk"
  )
  handle
    Connect.NotConnected "longest_match" => " (larger texts skipped: longest_match is not connected)"
  | Connect.NotConnected "parse_walk" => " (larger texts skipped: parse_walk is not connected)"

fun walk () =
  let val check = "the parse, by walking"
  in check_parse (check, Connect.parse_walk); pass (check, count texts ^ " texts")
  end

fun jump () =
  let
    val check = "the parse, by pointer jumping"
    val () = check_parse (check, Connect.parse_jump)
  in
    pass (check, count texts ^ " texts" ^ against_walk (check, Connect.parse_jump))
  end

fun sample () =
  let
    val check = "the parse, by pointer jumping over samples"
    val spacings = [1, 2, 3, 4, 16, 256]
    fun name k = check ^ " (spacing " ^ Int.toString k ^ ")"
    val () = List.app (fn k => check_parse (name k, Connect.parse_sample k)) spacings
    val large = against_walk (name 4, Connect.parse_sample 4)
    val _ = against_walk (name 256, Connect.parse_sample 256)
  in
    pass (check, count texts ^ " texts at " ^ count spacings ^ " spacings" ^ large)
  end

(* ---------- run one ---------- *)

val checks =
  [ ("sa", sa), ("nsv", nsv), ("seq", seq), ("nsv-par", nsv_par), ("match", match)
  , ("match-blocks", match_blocks), ("walk", walk), ("jump", jump), ("sample", sample)
  ]

fun guarded (name, f) =
  f ()
  handle Connect.NotConnected what =>
    ( say ("NOT CONNECTED  " ^ name ^ ": " ^ what ^ " is not bound in connect.sml")
    ; OS.Process.exit OS.Process.failure
    )

val () =
  case CommandLineArgs.positional () of
    ["all"] => List.app guarded checks
  | [name] =>
      (case List.find (fn (n, _) => n = name) checks of
         SOME c => guarded c
       | NONE => (say ("no check named " ^ name ^ ". Checks: " ^ String.concatWith " " (List.map #1 checks) ^ " all"); OS.Process.exit OS.Process.failure))
  | _ => (say ("usage: build/check NAME   (" ^ String.concatWith " " (List.map #1 checks) ^ " all)"); OS.Process.exit OS.Process.failure)

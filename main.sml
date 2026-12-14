(* build/main: factorize one file, check the result, and print lines the timing scripts read.
 *
 *   ./build/main FILE [-impl IMPL] [-expect FACTORS] [-repeat N] [-warmup SECONDS]
 *   ./build/main @mpl procs 8 -- FILE -impl par        (the processor count goes before --)
 *
 * -impl    which factorizer from connect.sml: seq (the sequential one, the default), par (the
 *          parallel one), brute (the brute-force reference; small files only), or sa (the reused
 *          suffix array alone: it is timed and checked, and nothing is factorized).
 *          par-walk, par-jump and par-sample-K (K is the sample spacing, for example
 *          par-sample-256) are the parallel one with that parse as its last stage. Any of
 *          those three can end in +bN to set the block size of the longest match stage,
 *          for example par-walk+b5000; without it the block size is 25000.
 * -expect  a file with one "start length" line per factor (length 0 = a literal); the output
 *          must have the same factors in the same order
 *
 * Prints: the input size, one line per run with its seconds, the factor count, and
 * "roundtrip ok" or the first byte that decodes wrongly. Exits with a failing status if a
 * check fails. *)

fun say s = print (s ^ "\n")
fun stop s = (say s; OS.Process.exit OS.Process.failure)

val path =
  case CommandLineArgs.positional () of
    [p] => p
  | _ => stop "usage: build/main FILE [-impl IMPL] [-expect FACTORS] [-repeat N]"

val impl = CommandLineArgs.parseString "impl" "seq"
val expect = CommandLineArgs.parseString "expect" ""

(* par-walk+b20000 -> ("par-walk", 20000) *)
val (program, block_size) =
  case String.fields (fn c => c = #"+") impl of
    [name, option] =>
      (case (String.isPrefix "b" option, Int.fromString (String.extract (option, 1, NONE))) of
         (true, SOME b) =>
           if b >= 1 andalso String.isPrefix "par-" name then (name, b)
           else stop ("-impl " ^ impl ^ ": +bN needs N of at least 1, on a par-... program")
       | _ => stop ("-impl " ^ impl ^ ": expected +bN after the program, for example +b20000"))
  | _ => (impl, 25000)

val factorize_with: Word8Vector.vector -> factor Seq.t =
  case program of
    "seq" => Connect.factorize_seq
  | "par" => Connect.factorize_par
  | "brute" => (fn v => Seq.fromList (factorize_brute v))
  | "sa" => (fn _ => Seq.empty ())
  | "par-walk" => Connect.factorize_par_with block_size "walk" Connect.parse_walk
  | "par-jump" => Connect.factorize_par_with block_size "jump" Connect.parse_jump
  | other =>
      let
        val prefix = "par-sample-"
        val spacing =
          if String.isPrefix prefix other then
            Int.fromString (String.extract (other, size prefix, NONE))
          else
            NONE
      in
        case spacing of
          SOME k =>
            if k >= 1 then
              Connect.factorize_par_with block_size "sample" (Connect.parse_sample k)
            else stop ("-impl " ^ other ^ ": the spacing must be at least 1")
        | NONE =>
            stop ("-impl " ^ other
                  ^ ": expected seq, par, par-walk, par-jump, par-sample-K, brute or sa")
      end

val bytes = ReadFile.contentsBinSeq path
val n = Seq.length bytes
val input = Word8Vector.tabulate (n, fn i => Seq.nth bytes i)

val () = say ("input " ^ path)
val () = say ("bytes " ^ Int.toString n)
val () = say ("impl " ^ impl)
val () = say ("procs " ^ Int.toString (Concurrency.numberOfProcessors))

(* -impl sa: time the suffix array alone, check that every position appears once, and stop *)
val () =
  if impl <> "sa" then ()
  else
    let
      val text = Byte.bytesToString input
      val sa = Benchmark.run impl (fn _ => Stage.run "suffix array" (fn () => Connect.suffix_array text))
      val seen = Array.array (n, false)
      val () = Util.for (0, Seq.length sa) (fn r =>
        let val p = Seq.nth sa r
        in if 0 <= p andalso p < n then Array.update (seen, p, true) else ()
        end)
    in
      if Seq.length sa = n andalso Array.all (fn b => b) seen then
        (say "suffix array ok"; OS.Process.exit OS.Process.success)
      else stop "suffix array FAILED: not every position appears exactly once"
    end

val factors =
  Benchmark.run impl (fn _ => factorize_with input)
  handle Connect.NotConnected what =>
    stop ("not connected: bind " ^ what ^ " in connect.sml")

val () = say ("factors " ^ Int.toString (Seq.length factors))

(* decode and compare, byte for byte *)
val decoded =
  decode factors
  handle e => stop ("roundtrip FAILED: decoding the factors raised " ^ General.exnName e)

val () =
  let
    val m = Word8Vector.length decoded
    fun loop i =
      if i >= Int.min (n, m) then
        (if n = m then say "roundtrip ok"
         else stop ("roundtrip FAILED: the factors decode to " ^ Int.toString m ^ " bytes, the input has " ^ Int.toString n))
      else if Word8Vector.sub (decoded, i) <> Word8Vector.sub (input, i) then
        stop ("roundtrip FAILED: first wrong byte at position " ^ Int.toString i)
      else loop (i + 1)
  in
    loop 0
  end

(* compare kinds and lengths with an expected factor list, if one was given *)
fun show_factor (pos, len) =
  (if len = 0 then "a literal" else "a copy of length " ^ Int.toString len) ^ " at position "
  ^ Int.toString pos

val () =
  if expect = "" then ()
  else
    let
      val numbers =
        List.mapPartial Int.fromString (String.tokens Char.isSpace (ReadFile.contents expect))
      fun pairs (a :: b :: rest, acc) = pairs (rest, (a, b) :: acc)
        | pairs (_, acc) = List.rev acc
      val expected = pairs (numbers, [])
      val m = Seq.length factors
      fun got (i, pos) =
        case Seq.nth factors i of
          Lit _ => ((pos, 0), pos + 1)
        | Copy (len, _) => ((pos, len), pos + len)
      fun loop (k, pos, []) =
            if k = m then say ("expected ok: " ^ Int.toString m ^ " factors match " ^ expect)
            else stop ("expected FAILED: factor " ^ Int.toString k ^ ": expected the output to end, got " ^ show_factor (#1 (got (k, pos))))
        | loop (k, pos, e :: es) =
            if k = m then
              stop ("expected FAILED: factor " ^ Int.toString k ^ ": expected " ^ show_factor e ^ ", but the output ends after " ^ Int.toString k ^ " factors")
            else
              let val (g, pos') = got (k, pos)
              in
                if g = e then loop (k + 1, pos', es)
                else stop ("expected FAILED: factor " ^ Int.toString k ^ ": expected " ^ show_factor e ^ ", got " ^ show_factor g)
              end
    in
      loop (0, 0, expected)
    end

fun build_min_tree_helper (current_level: int Seq.t) (acc: int Seq.t Seq.t) :
  int Seq.t Seq.t =
  if Seq.length current_level > 1 then
    let
      val n = (Seq.length current_level) div 2
      val next_level =
        Seq.tabulate
          (fn i =>
             let
               val a = Seq.nth current_level (i * 2)
               val b = Seq.nth current_level (i * 2 + 1)
             in
               Int.min (a, b)
             end) n
    in
      build_min_tree_helper next_level
        (Seq.append (acc, Seq.singleton next_level))
    end
  else
    acc

fun build_min_tree (rows: int Seq.t) : int Seq.t Seq.t =
  let
    val num_rows = Seq.length rows
    val padded_length = Util.boundPow2 num_rows
    val current_level =
      Seq.tabulate
        (fn i => if i < num_rows then Seq.nth rows i else valOf Int.maxInt)
        padded_length
  in
    build_min_tree_helper current_level (Seq.singleton current_level)
  end

fun nearest_smaller_values_par (rows: int Seq.t) : (int Seq.t * int Seq.t) =
  let
    val tree = build_min_tree rows
    val tree_height = Seq.length tree
    fun down_r (v: int) (h: int) (i: int) : int =
      if h = 0 then
        (Seq.nth (Seq.nth tree h) i)
      else
        let
          val lc = Seq.nth (Seq.nth tree (h - 1)) (2 * i)
        in
          if lc < v then down_r v (h - 1) (2 * i)
          else down_r v (h - 1) (2 * i + 1)
        end
    fun up_r (v: int) (h: int) (i: int) : int =
      if h = tree_height - 1 then
        ~1
      else if i mod 2 = 0 then
        if (Seq.nth (Seq.nth tree h) (i + 1)) < v then down_r v h (i + 1)
        else up_r v (h + 1) (i div 2)
      else
        up_r v (h + 1) (i div 2)
    fun search_right (i: int) : int =
      up_r (Seq.nth rows i) 0 i

    fun down_l (v: int) (h: int) (i: int) : int =
      if h = 0 then
        (Seq.nth (Seq.nth tree h) i)
      else
        let
          val rc = Seq.nth (Seq.nth tree (h - 1)) (2 * i + 1)
        in
          if rc < v then down_l v (h - 1) (2 * i + 1)
          else down_l v (h - 1) (2 * i)
        end
    fun up_l (v: int) (h: int) (i: int) : int =
      if h = tree_height - 1 then
        ~1
      else if i mod 2 = 1 then
        if (Seq.nth (Seq.nth tree h) (i - 1)) < v then down_l v h (i - 1)
        else up_l v (h + 1) (i div 2)
      else
        up_l v (h + 1) (i div 2)
    fun search_left (i: int) : int =
      up_l (Seq.nth rows i) 0 i

    val num_rows = Seq.length rows
    val below = Seq.tabulate search_right num_rows
    val above = Seq.tabulate search_left num_rows
  in
    (above, below)
  end

fun sort_candidates_by_position_par (sa: int Seq.t) (c: int Seq.t * int Seq.t) :
  (int * int) Seq.t =
  let
    val num_rows = Seq.length sa
    val sc: (int * int) array = ForkJoin.alloc num_rows
    val (above, below) = c
  in
    ForkJoin.parfor 5000 (0, num_rows) (fn i =>
      Array.update (sc, Seq.nth sa i, (Seq.nth above i, Seq.nth below i)));
    ArraySlice.full sc
  end

fun longest_match_par (input: Word8Vector.vector) : (int Seq.t * int Seq.t) =
  let
    val sa = SuffixArray.make (Byte.bytesToString input)
    val c = nearest_smaller_values_par sa
    val sc = sort_candidates_by_position_par sa c
    fun longest_match_at (i: int) : (int * int) =
      let
        val (a, b) = Seq.nth sc i
        val a_length = if a >= 0 then match_length input i a else 0
        val b_length = if b >= 0 then match_length input i b else 0
        val (length, pos) =
          if a_length > b_length then (a_length, a) else (b_length, b)
      in
        (length, pos)
      end
    val pairs = Seq.tabulate longest_match_at (Seq.length sa)
  in
    (Seq.map #1 pairs, Seq.map #2 pairs)
  end


fun match_length_from (input: Word8Vector.vector) (i: int) (j: int) (count: int) :
  int =
  match_length_helper input (i + count) (j + count) count

fun longest_match_blocks_from_candidates (block_size: int)
  (input: Word8Vector.vector) (sc: (int * int) Seq.t) : (int Seq.t * int Seq.t) =
  let
    val input_length = Word8Vector.length input

    fun longest_match_step (i: int) (prev_a_length: int) (prev_b_length: int) :
      (int * int) * (int * int) =
      let
        val (a, b) = Seq.nth sc i
        val above_head_start = Int.max (0, prev_a_length - 1)
        val below_head_start = Int.max (0, prev_b_length - 1)
        val a_length =
          if a >= 0 then match_length_from input i a above_head_start else 0
        val b_length =
          if b >= 0 then match_length_from input i b below_head_start else 0
        val (length, pos) =
          if a_length > b_length then (a_length, a) else (b_length, b)
      in
        ((length, pos), (a_length, b_length))
      end

    val lengths: int array = ForkJoin.alloc input_length
    val starts: int array = ForkJoin.alloc input_length

    fun longest_match_block (i: int) (hi: int) (prev_longest_pair: int * int) :
      unit =
      if i = hi then
        ()
      else
        let
          val (prev_a_length, prev_b_length) = prev_longest_pair
          val ((length, pos), longest_pair) =
            longest_match_step i prev_a_length prev_b_length
          val _ = Array.update (lengths, i, length)
          val _ = Array.update (starts, i, pos)
        in
          longest_match_block (i + 1) hi longest_pair
        end

    val num_blocks = (input_length + block_size - 1) div block_size
  in
    ForkJoin.parfor 1 (0, num_blocks) (fn i =>
      let
        val lo = i * block_size
        val hi = Int.min (lo + block_size, input_length)
      in
        longest_match_block lo hi (0, 0)
      end);
    (ArraySlice.full lengths, ArraySlice.full starts)
  end

fun longest_match_blocks_par (block_size: int) (input: Word8Vector.vector) :
  (int Seq.t * int Seq.t) =
  let
    val sa = SuffixArray.make (Byte.bytesToString input)
    val c = nearest_smaller_values_par sa
    val sc = sort_candidates_by_position_par sa c
  in
    longest_match_blocks_from_candidates block_size input sc
  end


fun parse_walk (input: Word8Vector.vector)
  ((lengths, starts): int Seq.t * int Seq.t) : factor Seq.t =
  let
    val input_length = Word8Vector.length input
    fun loop (i: int) (acc: factor list) : factor Seq.t =
      if i = input_length then
        Seq.fromList (List.rev acc)
      else
        let
          val factor_length = (Seq.nth lengths i)
          val factor_start = (Seq.nth starts i)
        in
          if factor_length = 0 then
            loop (i + 1) (Lit (Word8Vector.sub (input, i)) :: acc)
          else
            loop (i + factor_length)
              (Copy (factor_length, i - factor_start) :: acc)
        end
  in
    loop 0 []
  end


fun factor_pointers (lengths: int Seq.t) : int Seq.t =
  let
    val input_length = Seq.length lengths
    fun init_pointer (i: int) : int =
      if i < input_length then
        let
          val factor_length = (Seq.nth lengths i)
        in
          if factor_length = 0 then (i + 1)
          else (Int.min ((i + factor_length), input_length))
        end
      else
        input_length
  in
    Seq.tabulate init_pointer (input_length + 1)
  end

fun jump_marks (pointers: int Seq.t) : int Seq.t =
  let
    val num_marks = Seq.length pointers - 1

    val marks = (Seq.tabulate (fn i => if i = 0 then 1 else 0) num_marks)

    fun jump_round ((current_marks, current_pointers): int Seq.t * int Seq.t) :
      int Seq.t * int Seq.t =
      let
        fun get_new_pointer (i: int) : int =
          Seq.nth current_pointers (Seq.nth current_pointers i)
        val new_pointers = Seq.tabulate get_new_pointer (num_marks + 1)

        val new_marks = ForkJoin.alloc num_marks
        val _ = ForkJoin.parfor 5000 (0, num_marks) (fn i =>
          Array.update (new_marks, i, (Seq.nth current_marks i)))

        fun update_mark (i: int) : unit =
          let
            val m = Seq.nth current_marks i
            val p = Seq.nth current_pointers i
          in
            if m = 1 andalso p < num_marks then Array.update (new_marks, p, 1)
            else ()
          end
        val _ = ForkJoin.parfor 5000 (0, num_marks) update_mark
      in
        (ArraySlice.full new_marks, new_pointers)
      end

    fun run_rounds ((current_marks, current_pointers): int Seq.t * int Seq.t) :
      int Seq.t =
      if (Seq.nth current_pointers 0) = num_marks then current_marks
      else run_rounds (jump_round (current_marks, current_pointers))
  in
    run_rounds (marks, pointers)
  end

fun factors_from_marks (input: Word8Vector.vector)
  ((lengths, starts): int Seq.t * int Seq.t) (final_marks: int Seq.t) :
  factor Seq.t =
  let
    val input_length = Word8Vector.length input

    val (slots_prefix_sum, num_factors) = Seq.scan op+ 0 final_marks
    val factor_starts = ForkJoin.alloc num_factors
    fun write_start (i: int) : unit =
      let
        val m = Seq.nth final_marks i
        val s = Seq.nth slots_prefix_sum i
      in
        if m = 1 then Array.update (factor_starts, s, i) else ()
      end
    val _ = ForkJoin.parfor 5000 (0, input_length) write_start


    val factor_starts = ArraySlice.full factor_starts

    fun factor_at (i: int) : factor =
      let
        val f_len = Seq.nth lengths i
        val f_st = Seq.nth starts i
      in
        if f_len = 0 then Lit (Word8Vector.sub (input, i))
        else Copy (f_len, i - f_st)
      end
  in
    Seq.map factor_at factor_starts
  end

fun parse_jump (input: Word8Vector.vector)
  ((lengths, starts): int Seq.t * int Seq.t) : factor Seq.t =
  let
    val pointers = factor_pointers lengths
    val final_marks = jump_marks pointers
  in
    factors_from_marks input (lengths, starts) final_marks
  end


fun parse_sample (sample_spacing: int) (input: Word8Vector.vector)
  ((lengths, starts): int Seq.t * int Seq.t) : factor Seq.t =
  let
    val input_length = Word8Vector.length input
    val pointers = factor_pointers lengths
    val num_samples = (input_length + sample_spacing - 1) div sample_spacing
    fun walk_to_sample (j: int) : int =
      if j = input_length orelse (j mod sample_spacing) = 0 then j
      else walk_to_sample (Seq.nth pointers j)

    fun long_pointer_of (s: int) : int =
      if s = num_samples then
        num_samples
      else
        let
          val pos = s * sample_spacing
          val landing_pos = walk_to_sample (Seq.nth pointers pos)
          val landing_sample =
            if landing_pos = input_length then num_samples
            else landing_pos div sample_spacing
        in
          landing_sample
        end

    val long_pointers = ArraySlice.full
      (SeqBasis.tabulate (Int.max ((5000 div sample_spacing), 1))
         (0, num_samples + 1) long_pointer_of)


    val sample_marks = jump_marks long_pointers

    val position_marks = SeqBasis.tabulate 5000 (0, input_length) (fn _ => 0)

    fun mark_to_sample (i: int) : unit =
      if i = input_length orelse (i mod sample_spacing) = 0 then
        ()
      else
        ( Array.update (position_marks, i, 1)
        ; mark_to_sample (Seq.nth pointers i)
        )

    fun fill_from_sample (s: int) : unit =
      if (Seq.nth sample_marks s) = 1 then
        ( Array.update (position_marks, s * sample_spacing, 1)
        ; mark_to_sample (Seq.nth pointers (s * sample_spacing))
        )
      else
        ()

    val _ =
      ForkJoin.parfor (Int.max ((5000 div sample_spacing), 1)) (0, num_samples)
        fill_from_sample

    val position_marks = ArraySlice.full position_marks
  in
    factors_from_marks input (lengths, starts) position_marks
  end

fun factorize_par_with (block_size: int) (parse_name: string)
  (parse: Word8Vector.vector -> int Seq.t * int Seq.t -> factor Seq.t)
  (input: Word8Vector.vector) : factor Seq.t =
  let
    val sa = Stage.run "suffix array" (fn () =>
      SuffixArray.make (Byte.bytesToString input))
    val sc = Stage.run "nearest smaller values" (fn () =>
      sort_candidates_by_position_par sa (nearest_smaller_values_par sa))
    val (lengths, starts) = Stage.run "longest match" (fn () =>
      (longest_match_blocks_from_candidates block_size input sc))
  in
    Stage.run parse_name (fn () => parse input (lengths, starts))
  end

fun factorize_par (input: Word8Vector.vector) : factor Seq.t =
  let
    val block_size = 25000
    val sample_spacing = 256
  in
    factorize_par_with block_size "sample" (parse_sample sample_spacing) input
  end

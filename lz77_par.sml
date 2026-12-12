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
    val rlen = Seq.length rows
    val padded_length = Util.boundPow2 rlen
    val current_level =
      Seq.tabulate
        (fn i => if i < rlen then Seq.nth rows i else valOf Int.maxInt)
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

    val rows_n = Seq.length rows
    val below = Seq.tabulate search_right rows_n
    val above = Seq.tabulate search_left rows_n
  in
    (above, below)
  end

fun sort_candidates_by_position_par (sa: int Seq.t) (c: int Seq.t * int Seq.t) :
  (int * int) Seq.t =
  let
    val len = Seq.length sa
    val sc: (int * int) array = ForkJoin.alloc len
    val (above, below) = c
  in
    ForkJoin.parfor 5000 (0, len) (fn i =>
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

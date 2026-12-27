///|
priv struct TableNode[V] {
  hi : UInt64
  lo : UInt64
  plen : Int32
  mut val : V?
  mut left : Int32
  mut right : Int32
}

///|
priv struct RadixTree[V] {
  v4 : Bool
  nodes : Array[TableNode[V]]
  mut root : Int32
  mut count : Int32
}

///|
fn[V] RadixTree::new(v4 : Bool) -> RadixTree[V] {
  RadixTree::{ v4, nodes: [], root: -1, count: 0, }
}

///|
fn[V] RadixTree::alloc(
  self : RadixTree[V],
  hi : UInt64,
  lo : UInt64,
  plen : Int32,
  val : V?,
  left : Int32,
  right : Int32,
) -> Int32 {
  let id = self.nodes.length()
  self.nodes.push(TableNode::{ hi, lo, plen, val, left, right, })
  id
}

///|
fn[V] RadixTree::insert(
  self : RadixTree[V],
  hi : UInt64,
  lo : UInt64,
  plen : Int32,
  val : V,
) -> V? {
  let (mh, ml) = mask_pair(hi, lo, self.v4, plen)
  let mut old : V? = None
  self.root = self.insert_at(self.root, mh, ml, plen, val, fn(prev) {
    old = Some(prev)
  })
  match old {
    None => self.count = self.count + 1
    Some(_) => ()
  }
  old
}

///|
fn[V] RadixTree::insert_at(
  self : RadixTree[V],
  idx : Int32,
  hi : UInt64,
  lo : UInt64,
  plen : Int32,
  val : V,
  on_replace : (V) -> Unit,
) -> Int32 {
  if idx < 0 {
    return self.alloc(hi, lo, plen, Some(val), -1, -1)
  }
  let n = self.nodes[idx]
  let max_lcp = if n.plen < plen { n.plen } else { plen }
  let lcp = common_len(n.hi, n.lo, hi, lo, self.v4, max_lcp)
  if lcp < n.plen && lcp < plen {
    let (ph, pl) = mask_pair(hi, lo, self.v4, lcp)
    let leaf = self.alloc(hi, lo, plen, Some(val), -1, -1)
    let b = bit_at(hi, lo, self.v4, lcp)
    if b == 0 {
      return self.alloc(ph, pl, lcp, None, leaf, idx)
    } else {
      return self.alloc(ph, pl, lcp, None, idx, leaf)
    }
  }
  if plen == n.plen {
    match n.val {
      Some(prev) => on_replace(prev)
      None => ()
    }
    n.val = Some(val)
    return idx
  }
  if plen < n.plen {
    let b = bit_at(n.hi, n.lo, self.v4, plen)
    if b == 0 {
      return self.alloc(hi, lo, plen, Some(val), idx, -1)
    } else {
      return self.alloc(hi, lo, plen, Some(val), -1, idx)
    }
  }
  let b = bit_at(hi, lo, self.v4, n.plen)
  if b == 0 {
    n.left = self.insert_at(n.left, hi, lo, plen, val, on_replace)
  } else {
    n.right = self.insert_at(n.right, hi, lo, plen, val, on_replace)
  }
  idx
}

///|
fn[V] RadixTree::remove(
  self : RadixTree[V],
  hi : UInt64,
  lo : UInt64,
  plen : Int32,
) -> V? {
  let (mh, ml) = mask_pair(hi, lo, self.v4, plen)
  let mut removed : V? = None
  self.root = self.remove_at(self.root, mh, ml, plen, fn(v) {
    removed = Some(v)
  })
  match removed {
    Some(_) => self.count = self.count - 1
    None => ()
  }
  removed
}

///|
fn[V] RadixTree::remove_at(
  self : RadixTree[V],
  idx : Int32,
  hi : UInt64,
  lo : UInt64,
  plen : Int32,
  on_remove : (V) -> Unit,
) -> Int32 {
  if idx < 0 {
    return -1
  }
  let n = self.nodes[idx]
  let max_lcp = if n.plen < plen { n.plen } else { plen }
  let lcp = common_len(n.hi, n.lo, hi, lo, self.v4, max_lcp)
  if lcp < n.plen || plen < n.plen {
    return idx
  }
  if plen == n.plen {
    match n.val {
      Some(v) => {
        on_remove(v)
        n.val = None
      }
      None => return idx
    }
  } else {
    let b = bit_at(hi, lo, self.v4, n.plen)
    if b == 0 {
      n.left = self.remove_at(n.left, hi, lo, plen, on_remove)
    } else {
      n.right = self.remove_at(n.right, hi, lo, plen, on_remove)
    }
  }
  match n.val {
    Some(_) => idx
    None =>
      if n.left < 0 && n.right < 0 {
        -1
      } else if n.left < 0 {
        n.right
      } else if n.right < 0 {
        n.left
      } else {
        idx
      }
  }
}

///|
fn[V] RadixTree::exact(
  self : RadixTree[V],
  hi : UInt64,
  lo : UInt64,
  plen : Int32,
) -> V? {
  let (mh, ml) = mask_pair(hi, lo, self.v4, plen)
  let mut idx = self.root
  while idx >= 0 {
    let n = self.nodes[idx]
    let max_lcp = if n.plen < plen { n.plen } else { plen }
    let lcp = common_len(n.hi, n.lo, mh, ml, self.v4, max_lcp)
    if lcp < n.plen || plen < n.plen {
      return None
    }
    if plen == n.plen {
      return n.val
    }
    let b = bit_at(mh, ml, self.v4, n.plen)
    idx = if b == 0 { n.left } else { n.right }
  }
  None
}

///|
fn[V] RadixTree::lpm(
  self : RadixTree[V],
  hi : UInt64,
  lo : UInt64,
) -> (@moonip.Prefix, V)? {
  let mut idx = self.root
  let mut best : (@moonip.Prefix, V)? = None
  let limit = if self.v4 { 32 } else { 128 }
  while idx >= 0 {
    let n = self.nodes[idx]
    let lcp = common_len(n.hi, n.lo, hi, lo, self.v4, n.plen)
    if lcp < n.plen {
      break
    }
    match n.val {
      Some(v) =>
        best = Some((make_prefix_from_words(n.hi, n.lo, self.v4, n.plen), v))
      None => ()
    }
    if n.plen >= limit {
      break
    }
    let b = bit_at(hi, lo, self.v4, n.plen)
    idx = if b == 0 { n.left } else { n.right }
  }
  best
}

///|
fn[V] RadixTree::shorter(
  self : RadixTree[V],
  hi : UInt64,
  lo : UInt64,
  plen : Int32,
) -> Array[(@moonip.Prefix, V)] {
  let out : Array[(@moonip.Prefix, V)] = []
  let mut idx = self.root
  while idx >= 0 {
    let n = self.nodes[idx]
    if n.plen > plen {
      break
    }
    let lcp = common_len(n.hi, n.lo, hi, lo, self.v4, n.plen)
    if lcp < n.plen {
      break
    }
    match n.val {
      Some(v) =>
        out.push((make_prefix_from_words(n.hi, n.lo, self.v4, n.plen), v))
      None => ()
    }
    if n.plen == plen {
      break
    }
    let b = bit_at(hi, lo, self.v4, n.plen)
    idx = if b == 0 { n.left } else { n.right }
  }
  out
}

///|
fn[V] RadixTree::collect_sub(
  self : RadixTree[V],
  idx : Int32,
  out : Array[(@moonip.Prefix, V)],
) -> Unit {
  if idx < 0 {
    return
  }
  let n = self.nodes[idx]
  match n.val {
    Some(v) =>
      out.push((make_prefix_from_words(n.hi, n.lo, self.v4, n.plen), v))
    None => ()
  }
  self.collect_sub(n.left, out)
  self.collect_sub(n.right, out)
}

///|
fn[V] RadixTree::longer(
  self : RadixTree[V],
  hi : UInt64,
  lo : UInt64,
  plen : Int32,
) -> Array[(@moonip.Prefix, V)] {
  let out : Array[(@moonip.Prefix, V)] = []
  let mut idx = self.root
  while idx >= 0 {
    let n = self.nodes[idx]
    if n.plen >= plen {
      let lcp = common_len(n.hi, n.lo, hi, lo, self.v4, plen)
      if lcp == plen {
        self.collect_sub(idx, out)
      }
      break
    }
    let lcp = common_len(n.hi, n.lo, hi, lo, self.v4, n.plen)
    if lcp < n.plen {
      break
    }
    let b = bit_at(hi, lo, self.v4, n.plen)
    idx = if b == 0 { n.left } else { n.right }
  }
  out
}

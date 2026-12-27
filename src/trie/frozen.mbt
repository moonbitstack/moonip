///|
priv struct FlatNode {
  hi : UInt64
  lo : UInt64
  plen : Int32
  val_idx : Int32
  left : Int32
  right : Int32
}

///|
/// A frozen, flat, read-only longest-prefix-match table with 256-entry direct
/// first-byte dispatch arrays for zero-allocation lookup.
struct FrozenIpTable[V] {
  values : Array[V]
  prefixes : Array[@moonip.Prefix]
  v4_nodes : Array[FlatNode]
  v4_root : Int32
  v4_l0_node : Array[Int32]
  v4_l0_best : Array[Int32]
  v6_nodes : Array[FlatNode]
  v6_root : Int32
  v6_l0_node : Array[Int32]
  v6_l0_best : Array[Int32]
}

///|
fn[V] pack_tree(
  tree : RadixTree[V],
  values : Array[V],
  prefixes : Array[@moonip.Prefix],
) -> (Array[FlatNode], Int32, Array[Int32], Array[Int32]) {
  let flat : Array[FlatNode] = []
  fn emit(idx : Int32) -> Int32 {
    if idx < 0 {
      return -1
    }
    let n = tree.nodes[idx]
    let id = flat.length()
    let val_idx = match n.val {
      Some(v) => {
        let vi = values.length()
        values.push(v)
        prefixes.push(make_prefix_from_words(n.hi, n.lo, tree.v4, n.plen))
        vi
      }
      None => -1
    }
    flat.push(FlatNode::{
      hi: n.hi,
      lo: n.lo,
      plen: n.plen,
      val_idx,
      left: -1,
      right: -1,
    })
    let l = emit(n.left)
    let r = emit(n.right)
    flat[id] = FlatNode::{
      hi: n.hi,
      lo: n.lo,
      plen: n.plen,
      val_idx,
      left: l,
      right: r,
    }
    id
  }
  let root = emit(tree.root)
  let l0_node = Array::make(256, -1)
  let l0_best = Array::make(256, -1)
  for b = 0; b < 256; b = b + 1 {
    let (bh, bl) = if tree.v4 {
      (0UL, b.to_uint64() << 24)
    } else {
      (b.to_uint64() << 56, 0UL)
    }
    let mut idx = root
    let mut best = -1
    while idx >= 0 {
      let n = flat[idx]
      if n.plen >= 8 {
        if common_len(n.hi, n.lo, bh, bl, tree.v4, 8) == 8 {
          l0_node[b] = idx
        }
        break
      }
      if common_len(n.hi, n.lo, bh, bl, tree.v4, n.plen) < n.plen {
        break
      }
      if n.val_idx >= 0 {
        best = n.val_idx
      }
      let bit = bit_at(bh, bl, tree.v4, n.plen)
      idx = if bit == 0 { n.left } else { n.right }
    }
    l0_best[b] = best
  }
  (flat, root, l0_node, l0_best)
}

///|
fn[V] FrozenIpTable::from_table(table : IpTable[V]) -> FrozenIpTable[V] {
  let values : Array[V] = []
  let prefixes : Array[@moonip.Prefix] = []
  let (v4_nodes, v4_root, v4_l0_node, v4_l0_best) = pack_tree(
    table.v4,
    values,
    prefixes,
  )
  let (v6_nodes, v6_root, v6_l0_node, v6_l0_best) = pack_tree(
    table.v6,
    values,
    prefixes,
  )
  FrozenIpTable::{
    values,
    prefixes,
    v4_nodes,
    v4_root,
    v4_l0_node,
    v4_l0_best,
    v6_nodes,
    v6_root,
    v6_l0_node,
    v6_l0_best,
  }
}

///|
pub fn[V] FrozenIpTable::len(self : FrozenIpTable[V]) -> Int32 {
  self.values.length()
}

///|
pub fn[V] FrozenIpTable::is_empty(self : FrozenIpTable[V]) -> Bool {
  self.values.length() == 0
}

///|
/// Zero-allocation longest prefix match using the direct L0 first-byte table.
#alias("_[_]")
pub fn[V] FrozenIpTable::lpm(
  self : FrozenIpTable[V],
  addr : @moonip.Addr,
) -> (@moonip.Prefix, V)? {
  let v4 = addr.is_v4()
  let nodes = if v4 { self.v4_nodes } else { self.v6_nodes }
  let bucket = if v4 {
    ((addr.lo >> 24) & 0xFFUL).to_int()
  } else {
    ((addr.hi >> 56) & 0xFFUL).to_int()
  }
  let mut idx = if v4 {
    self.v4_l0_node[bucket]
  } else {
    self.v6_l0_node[bucket]
  }
  let mut best = if v4 {
    self.v4_l0_best[bucket]
  } else {
    self.v6_l0_best[bucket]
  }
  let limit = if v4 { 32 } else { 128 }
  while idx >= 0 {
    let n = nodes[idx]
    if common_len(n.hi, n.lo, addr.hi, addr.lo, v4, n.plen) < n.plen {
      break
    }
    if n.val_idx >= 0 {
      best = n.val_idx
    }
    if n.plen >= limit {
      break
    }
    let bit = bit_at(addr.hi, addr.lo, v4, n.plen)
    idx = if bit == 0 { n.left } else { n.right }
  }
  if best < 0 {
    None
  } else {
    Some((self.prefixes[best], self.values[best]))
  }
}

///|
/// Exact prefix lookup on the frozen table.
pub fn[V] FrozenIpTable::exact(
  self : FrozenIpTable[V],
  prefix : @moonip.Prefix,
) -> V? {
  let v4 = prefix.addr().is_v4()
  let nodes = if v4 { self.v4_nodes } else { self.v6_nodes }
  let mut idx = if v4 { self.v4_root } else { self.v6_root }
  let (mh, ml) = prefix_words(prefix)
  let plen = prefix.bits()
  while idx >= 0 {
    let n = nodes[idx]
    let max_lcp = if n.plen < plen { n.plen } else { plen }
    if common_len(n.hi, n.lo, mh, ml, v4, max_lcp) < n.plen || plen < n.plen {
      return None
    }
    if plen == n.plen {
      return if n.val_idx < 0 { None } else { Some(self.values[n.val_idx]) }
    }
    let bit = bit_at(mh, ml, v4, n.plen)
    idx = if bit == 0 { n.left } else { n.right }
  }
  None
}

///|
/// All stored ancestor prefixes covering `prefix`, shortest first.
pub fn[V] FrozenIpTable::shorter_prefixes(
  self : FrozenIpTable[V],
  prefix : @moonip.Prefix,
) -> Array[(@moonip.Prefix, V)] {
  let out : Array[(@moonip.Prefix, V)] = []
  let v4 = prefix.addr().is_v4()
  let nodes = if v4 { self.v4_nodes } else { self.v6_nodes }
  let mut idx = if v4 { self.v4_root } else { self.v6_root }
  let (mh, ml) = prefix_words(prefix)
  let plen = prefix.bits()
  while idx >= 0 {
    let n = nodes[idx]
    if n.plen > plen {
      break
    }
    if common_len(n.hi, n.lo, mh, ml, v4, n.plen) < n.plen {
      break
    }
    if n.val_idx >= 0 {
      out.push((self.prefixes[n.val_idx], self.values[n.val_idx]))
    }
    if n.plen == plen {
      break
    }
    let bit = bit_at(mh, ml, v4, n.plen)
    idx = if bit == 0 { n.left } else { n.right }
  }
  out
}

///|
fn[V] FrozenIpTable::collect_sub(
  self : FrozenIpTable[V],
  nodes : Array[FlatNode],
  idx : Int32,
  out : Array[(@moonip.Prefix, V)],
) -> Unit {
  if idx < 0 {
    return
  }
  let n = nodes[idx]
  if n.val_idx >= 0 {
    out.push((self.prefixes[n.val_idx], self.values[n.val_idx]))
  }
  self.collect_sub(nodes, n.left, out)
  self.collect_sub(nodes, n.right, out)
}

///|
/// All stored descendant prefixes inside `prefix`.
pub fn[V] FrozenIpTable::longer_prefixes(
  self : FrozenIpTable[V],
  prefix : @moonip.Prefix,
) -> Array[(@moonip.Prefix, V)] {
  let out : Array[(@moonip.Prefix, V)] = []
  let v4 = prefix.addr().is_v4()
  let nodes = if v4 { self.v4_nodes } else { self.v6_nodes }
  let mut idx = if v4 { self.v4_root } else { self.v6_root }
  let (mh, ml) = prefix_words(prefix)
  let plen = prefix.bits()
  while idx >= 0 {
    let n = nodes[idx]
    if n.plen >= plen {
      if common_len(n.hi, n.lo, mh, ml, v4, plen) == plen {
        self.collect_sub(nodes, idx, out)
      }
      break
    }
    if common_len(n.hi, n.lo, mh, ml, v4, n.plen) < n.plen {
      break
    }
    let bit = bit_at(mh, ml, v4, n.plen)
    idx = if bit == 0 { n.left } else { n.right }
  }
  out
}

///|
/// All stored entries in the frozen table.
pub fn[V] FrozenIpTable::entries(
  self : FrozenIpTable[V],
) -> Array[(@moonip.Prefix, V)] {
  Array::makei(self.values.length(), fn(i) {
    (self.prefixes[i], self.values[i])
  })
}

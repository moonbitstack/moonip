///|
priv struct SetNode {
  hi : UInt64
  lo : UInt64
  plen : Int32
  mut full : Bool
  mut left : Int32
  mut right : Int32
}

///|
priv struct SetTrie {
  v4 : Bool
  nodes : Array[SetNode]
  mut root : Int32
}

///|
fn SetTrie::new(v4 : Bool) -> SetTrie {
  SetTrie::{ v4, nodes: [], root: -1, }
}

///|
fn SetTrie::alloc(
  self : SetTrie,
  hi : UInt64,
  lo : UInt64,
  plen : Int32,
  full : Bool,
  left : Int32,
  right : Int32,
) -> Int32 {
  let id = self.nodes.length()
  self.nodes.push(SetNode::{ hi, lo, plen, full, left, right, })
  id
}

///|
fn SetTrie::contains_addr(self : SetTrie, hi : UInt64, lo : UInt64) -> Bool {
  let mut idx = self.root
  while idx >= 0 {
    let n = self.nodes[idx]
    let lcp = common_len(n.hi, n.lo, hi, lo, self.v4, n.plen)
    if lcp < n.plen {
      return false
    }
    if n.full {
      return true
    }
    let limit = if self.v4 { 32 } else { 128 }
    if n.plen >= limit {
      return false
    }
    let b = bit_at(hi, lo, self.v4, n.plen)
    idx = if b == 0 { n.left } else { n.right }
  }
  false
}

///|
fn SetTrie::insert_at(
  self : SetTrie,
  idx : Int32,
  hi : UInt64,
  lo : UInt64,
  plen : Int32,
) -> Int32 {
  if idx < 0 {
    return self.alloc(hi, lo, plen, true, -1, -1)
  }
  let n = self.nodes[idx]
  let max_lcp = if n.plen < plen { n.plen } else { plen }
  let lcp = common_len(n.hi, n.lo, hi, lo, self.v4, max_lcp)
  if lcp < n.plen && lcp < plen {
    let (ph, pl) = mask_pair(hi, lo, self.v4, lcp)
    if n.full && n.plen == lcp + 1 && plen == lcp + 1 {
      return self.alloc(ph, pl, lcp, true, -1, -1)
    }
    let leaf = self.alloc(hi, lo, plen, true, -1, -1)
    let b = bit_at(hi, lo, self.v4, lcp)
    if b == 0 {
      return self.alloc(ph, pl, lcp, false, leaf, idx)
    } else {
      return self.alloc(ph, pl, lcp, false, idx, leaf)
    }
  }
  if plen <= n.plen {
    // New prefix covers this entire subtree.
    n.full = true
    n.left = -1
    n.right = -1
    return idx
  }
  // n.plen < plen and n is a prefix of new prefix.
  if n.full {
    return idx
  }
  let b = bit_at(hi, lo, self.v4, n.plen)
  if b == 0 {
    n.left = self.insert_at(n.left, hi, lo, plen)
  } else {
    n.right = self.insert_at(n.right, hi, lo, plen)
  }
  if n.left >= 0 && n.right >= 0 {
    let l = self.nodes[n.left]
    let r = self.nodes[n.right]
    if l.full && r.full && l.plen == n.plen + 1 && r.plen == n.plen + 1 {
      n.full = true
      n.left = -1
      n.right = -1
    }
  }
  idx
}

///|
fn SetTrie::collect_into(
  self : SetTrie,
  idx : Int32,
  out : Array[@moonip.Prefix],
) -> Unit {
  if idx < 0 {
    return
  }
  let n = self.nodes[idx]
  if n.full {
    out.push(make_prefix_from_words(n.hi, n.lo, self.v4, n.plen))
    return
  }
  self.collect_into(n.left, out)
  self.collect_into(n.right, out)
}

///|
/// A compressed radix-tree set of IPv4 and IPv6 addresses supporting canonical
/// minimal CIDR representation and Boolean set algebra.
struct IpSet {
  mut v4 : SetTrie
  mut v6 : SetTrie
}

///|
/// Create an empty `IpSet`.
pub fn IpSet::new() -> IpSet {
  IpSet::{ v4: SetTrie::new(true), v6: SetTrie::new(false), }
}

///|
/// Build an `IpSet` from a slice of CIDR prefixes.
pub fn IpSet::from_prefixes(prefixes : ArrayView[@moonip.Prefix]) -> IpSet {
  let s = IpSet::new()
  for p in prefixes {
    s.insert(p)
  }
  s
}

///|
/// Build an `IpSet` from a slice of inclusive IP ranges.
pub fn IpSet::from_ranges(ranges : ArrayView[@moonip.IpRange]) -> IpSet {
  let s = IpSet::new()
  for r in ranges {
    s.insert_range(r)
  }
  s
}

///|
fn rebuild_from(prefixes : ArrayView[@moonip.Prefix]) -> IpSet {
  let s = IpSet::new()
  for p in @moonip.collapse(prefixes) {
    let (hi, lo) = prefix_words(p)
    if p.addr().is_v4() {
      s.v4.root = s.v4.insert_at(s.v4.root, hi, lo, p.bits())
    } else {
      s.v6.root = s.v6.insert_at(s.v6.root, hi, lo, p.bits())
    }
  }
  s
}

///|
/// Insert a CIDR prefix into the set.
pub fn IpSet::insert(self : IpSet, prefix : @moonip.Prefix) -> Unit {
  let (hi, lo) = prefix_words(prefix)
  if prefix.addr().is_v4() {
    self.v4.root = self.v4.insert_at(self.v4.root, hi, lo, prefix.bits())
  } else {
    self.v6.root = self.v6.insert_at(self.v6.root, hi, lo, prefix.bits())
  }
}

///|
/// Insert a single IP address into the set.
pub fn IpSet::insert_addr(self : IpSet, addr : @moonip.Addr) -> Unit {
  let p = @moonip.Prefix::new(addr, addr.bits()) catch { _ => return }
  self.insert(p)
}

///|
/// Insert an inclusive IP range into the set.
pub fn IpSet::insert_range(self : IpSet, range : @moonip.IpRange) -> Unit {
  for p in range.to_prefixes() {
    self.insert(p)
  }
}

///|
/// Remove a CIDR prefix from the set.
pub fn IpSet::remove(self : IpSet, prefix : @moonip.Prefix) -> Unit {
  let cut = prefix.masked()
  let next : Array[@moonip.Prefix] = []
  for p in self.to_array() {
    if p.addr().is_v4() == cut.addr().is_v4() {
      let parts = p.exclude(cut) catch { _ => [p] }
      for part in parts {
        next.push(part)
      }
    } else {
      next.push(p)
    }
  }
  let rebuilt = rebuild_from(next)
  self.v4 = rebuilt.v4
  self.v6 = rebuilt.v6
}

///|
/// Remove a single IP address from the set.
pub fn IpSet::remove_addr(self : IpSet, addr : @moonip.Addr) -> Unit {
  let p = @moonip.Prefix::new(addr, addr.bits()) catch { _ => return }
  self.remove(p)
}

///|
/// Whether `addr` is a member of the set.
#alias("_[_]")
pub fn IpSet::contains(self : IpSet, addr : @moonip.Addr) -> Bool {
  if addr.is_v4() {
    self.v4.contains_addr(addr.hi, addr.lo)
  } else {
    self.v6.contains_addr(addr.hi, addr.lo)
  }
}

///|
/// Whether every address in `prefix` is contained in the set.
pub fn IpSet::contains_prefix(self : IpSet, prefix : @moonip.Prefix) -> Bool {
  let target = prefix.masked()
  for p in self.to_array() {
    if target.is_subnet_of(p) {
      return true
    }
  }
  false
}

///|
/// Return the canonical minimal list of prefixes representing the set.
pub fn IpSet::to_array(self : IpSet) -> Array[@moonip.Prefix] {
  let out : Array[@moonip.Prefix] = []
  self.v4.collect_into(self.v4.root, out)
  self.v6.collect_into(self.v6.root, out)
  out
}

///|
/// Lazily iterate over the canonical minimal prefixes in the set.
pub fn IpSet::prefixes(self : IpSet) -> Iter[@moonip.Prefix] {
  self.to_array().iter()
}

///|
/// Number of canonical minimal prefixes in the set.
pub fn IpSet::len(self : IpSet) -> Int32 {
  self.to_array().length()
}

///|
/// Whether the set contains no addresses.
pub fn IpSet::is_empty(self : IpSet) -> Bool {
  self.v4.root < 0 && self.v6.root < 0
}

///|
/// Set union (`A | B`).
pub fn IpSet::union(self : IpSet, other : IpSet) -> IpSet {
  let all = self.to_array()
  for p in other.to_array() {
    all.push(p)
  }
  rebuild_from(all)
}

///|
/// Set difference (`A - B`).
pub fn IpSet::diff(self : IpSet, other : IpSet) -> IpSet {
  let mut cur = self.to_array()
  for cut in other.to_array() {
    let next : Array[@moonip.Prefix] = []
    for p in cur {
      if p.addr().is_v4() == cut.addr().is_v4() {
        let parts = p.exclude(cut) catch { _ => [p] }
        for part in parts {
          next.push(part)
        }
      } else {
        next.push(p)
      }
    }
    cur = next
  }
  rebuild_from(cur)
}

///|
/// Set intersection (`A & B`).
pub fn IpSet::inter(self : IpSet, other : IpSet) -> IpSet {
  let out : Array[@moonip.Prefix] = []
  let b = other.to_array()
  for p in self.to_array() {
    for q in b {
      if p.addr().is_v4() == q.addr().is_v4() && p.overlaps(q) {
        if p.bits() >= q.bits() {
          out.push(p)
        } else {
          out.push(q)
        }
      }
    }
  }
  rebuild_from(out)
}

///|
/// Set complement within both address families (`0.0.0.0/0` and `::/0`).
pub fn IpSet::complement(self : IpSet) -> IpSet {
  let univ = IpSet::new()
  univ.insert(make_prefix_from_words(0UL, 0UL, true, 0))
  univ.insert(make_prefix_from_words(0UL, 0UL, false, 0))
  univ.diff(self)
}

///|
pub impl BitOr for IpSet with fn lor(self, other) {
  self.union(other)
}

///|
pub impl BitAnd for IpSet with fn land(self, other) {
  self.inter(other)
}

///|
pub impl Sub for IpSet with fn sub(self, other) {
  self.diff(other)
}

///|
pub impl Eq for IpSet with fn equal(self, other) {
  self.to_array() == other.to_array()
}

///|
pub extend IpSet with Eq::{equal, not_equal}

///|
pub impl @debug.Debug for IpSet with fn to_repr(self) {
  @debug.Debug::to_repr(self.to_array())
}

///|
pub extend IpSet with @debug.Debug::{to_repr}

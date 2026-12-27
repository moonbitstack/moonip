///|
/// A mutable compressed radix-tree routing table mapping IPv4/IPv6 CIDR
/// prefixes to arbitrary values `V`, supporting exact lookup, longest prefix
/// match (LPM), ancestor/descendant queries, and freezing to a flat table.
struct IpTable[V] {
  v4 : RadixTree[V]
  v6 : RadixTree[V]
}

///|
pub fn[V] IpTable::new() -> IpTable[V] {
  IpTable::{ v4: RadixTree::new(true), v6: RadixTree::new(false), }
}

///|
pub fn[V] IpTable::len(self : IpTable[V]) -> Int32 {
  self.v4.count + self.v6.count
}

///|
pub fn[V] IpTable::is_empty(self : IpTable[V]) -> Bool {
  self.len() == 0
}

///|
pub fn[V] IpTable::insert(
  self : IpTable[V],
  prefix : @moonip.Prefix,
  value : V,
) -> V? {
  let (hi, lo) = prefix_words(prefix)
  if prefix.addr().is_v4() {
    self.v4.insert(hi, lo, prefix.bits(), value)
  } else {
    self.v6.insert(hi, lo, prefix.bits(), value)
  }
}

///|
pub fn[V] IpTable::remove(self : IpTable[V], prefix : @moonip.Prefix) -> V? {
  let (hi, lo) = prefix_words(prefix)
  if prefix.addr().is_v4() {
    self.v4.remove(hi, lo, prefix.bits())
  } else {
    self.v6.remove(hi, lo, prefix.bits())
  }
}

///|
pub fn[V] IpTable::exact(self : IpTable[V], prefix : @moonip.Prefix) -> V? {
  let (hi, lo) = prefix_words(prefix)
  if prefix.addr().is_v4() {
    self.v4.exact(hi, lo, prefix.bits())
  } else {
    self.v6.exact(hi, lo, prefix.bits())
  }
}

///|
/// Longest prefix match for `addr`.
#alias("_[_]")
pub fn[V] IpTable::lpm(
  self : IpTable[V],
  addr : @moonip.Addr,
) -> (@moonip.Prefix, V)? {
  if addr.is_v4() {
    self.v4.lpm(addr.hi, addr.lo)
  } else {
    self.v6.lpm(addr.hi, addr.lo)
  }
}

///|
/// All stored ancestor prefixes covering `prefix`, shortest first.
pub fn[V] IpTable::shorter_prefixes(
  self : IpTable[V],
  prefix : @moonip.Prefix,
) -> Array[(@moonip.Prefix, V)] {
  let (hi, lo) = prefix_words(prefix)
  if prefix.addr().is_v4() {
    self.v4.shorter(hi, lo, prefix.bits())
  } else {
    self.v6.shorter(hi, lo, prefix.bits())
  }
}

///|
/// All stored descendant prefixes inside `prefix`.
pub fn[V] IpTable::longer_prefixes(
  self : IpTable[V],
  prefix : @moonip.Prefix,
) -> Array[(@moonip.Prefix, V)] {
  let (hi, lo) = prefix_words(prefix)
  if prefix.addr().is_v4() {
    self.v4.longer(hi, lo, prefix.bits())
  } else {
    self.v6.longer(hi, lo, prefix.bits())
  }
}

///|
/// All stored `(Prefix, V)` entries in the table.
pub fn[V] IpTable::entries(self : IpTable[V]) -> Array[(@moonip.Prefix, V)] {
  let out : Array[(@moonip.Prefix, V)] = []
  self.v4.collect_sub(self.v4.root, out)
  self.v6.collect_sub(self.v6.root, out)
  out
}

///|
/// Compile this mutable table into a flat read-only `FrozenIpTable[V]` with
/// direct 256-entry L0 first-byte dispatch tables.
pub fn[V] IpTable::freeze(self : IpTable[V]) -> FrozenIpTable[V] {
  FrozenIpTable::from_table(self)
}

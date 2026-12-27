///|
/// An inclusive closed interval of same-family IP addresses `[first, last]`.
/// Zones are stripped on construction.
pub struct IpRange {
  first : Addr
  last : Addr
}

///|
/// Construct an inclusive IP range from `first` through `last`.
pub fn IpRange::new(first : Addr, last : Addr) -> IpRange raise Refused {
  if first.v4 != last.v4 {
    raise Refused::Family
  }
  let a = make_addr(first.hi, first.lo, first.v4, None)
  let b = make_addr(last.hi, last.lo, last.v4, None)
  if a.compare(b) > 0 {
    raise Refused::Reversed
  }
  IpRange::{ first: a, last: b, }
}

///|
/// Convert a CIDR `Prefix` into its exact inclusive address range.
pub fn IpRange::from_prefix(prefix : Prefix) -> IpRange {
  let block = prefix.masked()
  IpRange::{ first: block.net, last: last_addr(block), }
}

///|
/// Parse an IP range from `"first-last"`, CIDR `"addr/len"`, or a single IP
/// `"addr"`.
#callsite(autofill(loc))
pub fn IpRange::parse(
  text : StringView,
  loc~ : SourceLoc,
) -> IpRange raise Refused {
  let _ = loc
  let n = text.char_length()
  let mut dash = -1
  let mut has_slash = false
  let mut i = 0
  while i < n {
    let c = text.get_char(i).unwrap()
    if c == '-' {
      if dash >= 0 {
        raise Refused::Malformed(at=i)
      }
      dash = i
    } else if c == '/' {
      has_slash = true
    }
    i = i + 1
  }
  if dash >= 0 {
    if dash == 0 || dash + 1 >= n {
      raise Refused::Malformed(at=dash)
    }
    let first = Addr::parse(string_between(text, 0, dash))
    let last = Addr::parse(string_between(text, dash + 1, n))
    IpRange::new(first, last)
  } else if has_slash {
    IpRange::from_prefix(Prefix::parse(text, strict=false))
  } else {
    let addr = Addr::parse(text)
    IpRange::new(addr, addr)
  }
}

///|
pub fn IpRange::first(self : IpRange) -> Addr {
  self.first
}

///|
pub fn IpRange::last(self : IpRange) -> Addr {
  self.last
}

///|
pub fn IpRange::is_v4(self : IpRange) -> Bool {
  self.first.v4
}

///|
pub fn IpRange::is_v6(self : IpRange) -> Bool {
  !self.first.v4
}

///|
/// Whether `addr` falls within `[first, last]` (ignoring any zone).
pub fn IpRange::contains(self : IpRange, addr : Addr) -> Bool {
  if self.first.v4 != addr.v4 {
    return false
  }
  let stripped = make_addr(addr.hi, addr.lo, addr.v4, None)
  stripped.compare(self.first) >= 0 && stripped.compare(self.last) <= 0
}

///|
/// Whether this range completely covers `other`.
pub fn IpRange::contains_range(self : IpRange, other : IpRange) -> Bool {
  if self.first.v4 != other.first.v4 {
    return false
  }
  self.first.compare(other.first) <= 0 && other.last.compare(self.last) <= 0
}

///|
/// Whether two ranges share at least one address.
pub fn IpRange::overlaps(self : IpRange, other : IpRange) -> Bool {
  if self.first.v4 != other.first.v4 {
    return false
  }
  self.first.compare(other.last) <= 0 && other.first.compare(self.last) <= 0
}

///|
/// Merge two overlapping or immediately adjacent same-family ranges.
pub fn IpRange::merge(self : IpRange, other : IpRange) -> IpRange? {
  if self.first.v4 != other.first.v4 {
    return None
  }
  let (a, b) = if self.first.compare(other.first) <= 0 {
    (self, other)
  } else {
    (other, self)
  }
  let adjacent = match a.last.next() {
    Some(n) => n.compare(b.first) >= 0
    None => true
  }
  if a.overlaps(b) || adjacent {
    let end = if a.last.compare(b.last) >= 0 { a.last } else { b.last }
    Some(IpRange::{ first: a.first, last: end, })
  } else {
    None
  }
}

///|
/// Decompose this closed interval into the minimal list of CIDR prefixes.
pub fn IpRange::to_prefixes(self : IpRange) -> Array[Prefix] {
  summarize(self.first, self.last) catch {
    _ => []
  }
}

///|
/// The number of addresses in `[first, last]`, or `None` if it exceeds `UInt64`.
pub fn IpRange::size(self : IpRange) -> UInt64? {
  let (dhi, dlo) = sub128(
    self.last.hi,
    self.last.lo,
    self.first.hi,
    self.first.lo,
  )
  if dhi != 0UL || dlo == 0xFFFF_FFFF_FFFF_FFFFUL {
    None
  } else {
    Some(dlo + 1UL)
  }
}

///|
/// Lazily iterate over every address in `[first, last]`, ascending.
pub fn IpRange::iter(self : IpRange) -> Iter[Addr] {
  let stop = self.last
  let mut cur : Addr? = Some(self.first)
  Iter::Iter(fn() {
    match cur {
      None => None
      Some(addr) => {
        cur = if addr.compare(stop) >= 0 { None } else { addr.next() }
        Some(addr)
      }
    }
  })
}

///|
/// Sort and merge overlapping or adjacent ranges within each family (IPv4 first).
pub fn collapse_ranges(ranges : ArrayView[IpRange]) -> Array[IpRange] {
  let v4 : Array[IpRange] = []
  let v6 : Array[IpRange] = []
  for r in ranges {
    if r.is_v4() {
      v4.push(r)
    } else {
      v6.push(r)
    }
  }
  let out = collapse_range_family(v4)
  for r in collapse_range_family(v6) {
    out.push(r)
  }
  out
}

///|
fn collapse_range_family(ranges : Array[IpRange]) -> Array[IpRange] {
  ranges.sort()
  let out : Array[IpRange] = []
  for r in ranges {
    if out.length() == 0 {
      out.push(r)
    } else {
      let last = out[out.length() - 1]
      match last.merge(r) {
        Some(merged) => out[out.length() - 1] = merged
        None => out.push(r)
      }
    }
  }
  out
}

///|
pub impl Eq for IpRange with fn equal(self, other) {
  self.first == other.first && self.last == other.last
}

///|
pub extend IpRange with Eq::{equal, not_equal}

///|
pub impl Compare for IpRange with fn compare(self, other) {
  let o = self.first.compare(other.first)
  if o != 0 {
    o
  } else {
    self.last.compare(other.last)
  }
}

///|
pub extend IpRange with Compare::{compare, lt, gt, le, ge}

///|
pub impl Hash for IpRange with fn hash_combine(self, hasher) {
  Hash::hash_combine(self.first, hasher)
  Hash::hash_combine(self.last, hasher)
}

///|
pub extend IpRange with Hash::{hash, hash_combine}

///|
pub impl Show for IpRange with fn to_string(self) {
  if self.first == self.last {
    self.first.to_string()
  } else {
    self.first.to_string() + "-" + self.last.to_string()
  }
}

///|
pub extend IpRange with Show::{to_string, output}

///|
pub impl Debug for IpRange with fn to_repr(self) {
  Repr::Repr(self.to_string())
}

///|
pub extend IpRange with @debug.Debug::{to_repr}

///|
/// Serialize this range as a JSON string.
pub impl ToJson for IpRange with fn to_json(self) {
  Json::string(self.to_string())
}

///|
pub extend IpRange with ToJson::{to_json}

///|
pub impl @json.FromJson for IpRange with fn from_json(json, path) {
  match json {
    String(s) =>
      IpRange::parse(s) catch {
        err => raise @json.JsonDecodeError((path, err.to_string()))
      }
    _ =>
      raise @json.JsonDecodeError((path, "IpRange::from_json: expected string"))
  }
}

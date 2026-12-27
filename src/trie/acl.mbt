///|
/// An inclusive TCP/UDP port interval `[start, end]`.
pub struct PortRange {
  start : Int32
  end : Int32
}

///|
pub fn PortRange::new(
  start : Int32,
  end : Int32,
) -> PortRange raise @moonip.Refused {
  if start < 0 || start > 65535 {
    raise @moonip.Refused::OutOfRange(limit=65535, got=start)
  }
  if end < 0 || end > 65535 {
    raise @moonip.Refused::OutOfRange(limit=65535, got=end)
  }
  if start > end {
    raise @moonip.Refused::Reversed
  }
  PortRange::{ start, end, }
}

///|
pub fn PortRange::any() -> PortRange {
  PortRange::{ start: 0, end: 65535, }
}

///|
pub fn PortRange::single(port : Int32) -> PortRange raise @moonip.Refused {
  PortRange::new(port, port)
}

///|
pub fn PortRange::contains(self : PortRange, port : Int32) -> Bool {
  port >= self.start && port <= self.end
}

///|
pub fn PortRange::is_subset_of(self : PortRange, other : PortRange) -> Bool {
  other.start <= self.start && self.end <= other.end
}

///|
pub fn PortRange::overlaps(self : PortRange, other : PortRange) -> Bool {
  self.start <= other.end && other.start <= self.end
}

///|
pub impl Eq for PortRange with fn equal(self, other) {
  self.start == other.start && self.end == other.end
}

///|
pub extend PortRange with Eq::{equal, not_equal}

///|
pub impl Show for PortRange with fn to_string(self) {
  if self.start == self.end {
    self.start.to_string()
  } else {
    self.start.to_string() + "-" + self.end.to_string()
  }
}

///|
pub extend PortRange with Show::{to_string, output}

///|
/// A single firewall / gateway ACL rule matching source & destination ranges,
/// port intervals, and optional IP protocol number.
pub struct AclRule[Action] {
  src : @moonip.IpRange?
  dst : @moonip.IpRange?
  src_port : PortRange
  dst_port : PortRange
  proto : Byte?
  action : Action
}

///|
pub fn[Action] AclRule::new(
  action : Action,
  src~ : @moonip.IpRange? = None,
  dst~ : @moonip.IpRange? = None,
  src_port~ : PortRange = PortRange::any(),
  dst_port~ : PortRange = PortRange::any(),
  proto~ : Byte? = None,
) -> AclRule[Action] {
  AclRule::{ src, dst, src_port, dst_port, proto, action, }
}

///|
fn range_covers(outer : @moonip.IpRange?, inner : @moonip.IpRange?) -> Bool {
  match (outer, inner) {
    (None, _) => true
    (Some(_), None) => false
    (Some(o), Some(i)) => o.contains_range(i)
  }
}

///|
fn range_matches(filter : @moonip.IpRange?, addr : @moonip.Addr) -> Bool {
  match filter {
    None => true
    Some(r) => r.contains(addr)
  }
}

///|
fn[Action] AclRule::matches(
  self : AclRule[Action],
  src : @moonip.Addr,
  dst : @moonip.Addr,
  src_port : Int32,
  dst_port : Int32,
  proto : Byte?,
) -> Bool {
  if !range_matches(self.src, src) || !range_matches(self.dst, dst) {
    return false
  }
  if !self.src_port.contains(src_port) || !self.dst_port.contains(dst_port) {
    return false
  }
  match (self.proto, proto) {
    (None, _) => true
    (Some(_), None) => false
    (Some(a), Some(b)) => a == b
  }
}

///|
fn[Action] AclRule::covers(
  self : AclRule[Action],
  other : AclRule[Action],
) -> Bool {
  if !range_covers(self.src, other.src) || !range_covers(self.dst, other.dst) {
    return false
  }
  if !other.src_port.is_subset_of(self.src_port) ||
    !other.dst_port.is_subset_of(self.dst_port) {
    return false
  }
  match (self.proto, other.proto) {
    (None, _) => true
    (Some(_), None) => false
    (Some(a), Some(b)) => a == b
  }
}

///|
/// An ordered first-match access control list (ACL) with static dead-rule
/// shadow detection.
pub struct IpAcl[Action] {
  rules : Array[AclRule[Action]]
  default_action : Action
}

///|
pub fn[Action] IpAcl::new(default_action : Action) -> IpAcl[Action] {
  IpAcl::{ rules: [], default_action, }
}

///|
pub fn[Action] IpAcl::from_rules(
  rules : ArrayView[AclRule[Action]],
  default_action : Action,
) -> IpAcl[Action] {
  let out : Array[AclRule[Action]] = []
  for r in rules {
    out.push(r)
  }
  IpAcl::{ rules: out, default_action, }
}

///|
pub fn[Action] IpAcl::push(
  self : IpAcl[Action],
  rule : AclRule[Action],
) -> Unit {
  self.rules.push(rule)
}

///|
pub fn[Action] IpAcl::len(self : IpAcl[Action]) -> Int32 {
  self.rules.length()
}

///|
/// Evaluate the first matching rule and return `(rule_index, action)`, or
/// `(-1, default_action)` if no rule matches.
pub fn[Action] IpAcl::evaluate_idx(
  self : IpAcl[Action],
  src : @moonip.Addr,
  dst : @moonip.Addr,
  src_port~ : Int32 = 0,
  dst_port~ : Int32 = 0,
  proto~ : Byte? = None,
) -> (Int32, Action) {
  for i = 0; i < self.rules.length(); i = i + 1 {
    let r = self.rules[i]
    if r.matches(src, dst, src_port, dst_port, proto) {
      return (i, r.action)
    }
  }
  (-1, self.default_action)
}

///|
/// Evaluate the first matching rule and return its action (or `default_action`).
pub fn[Action] IpAcl::evaluate(
  self : IpAcl[Action],
  src : @moonip.Addr,
  dst : @moonip.Addr,
  src_port~ : Int32 = 0,
  dst_port~ : Int32 = 0,
  proto~ : Byte? = None,
) -> Action {
  self.evaluate_idx(src, dst, src_port~, dst_port~, proto~).1
}

///|
/// Statically detect every later rule completely shadowed by an earlier rule.
/// Returns `(shadower_index, shadowed_index)` pairs.
pub fn[Action] IpAcl::find_shadowed_rules(
  self : IpAcl[Action],
) -> Array[(Int32, Int32)] {
  let pairs : Array[(Int32, Int32)] = []
  let n = self.rules.length()
  for j = 1; j < n; j = j + 1 {
    for i = 0; i < j; i = i + 1 {
      if self.rules[i].covers(self.rules[j]) {
        pairs.push((i, j))
        break
      }
    }
  }
  pairs
}

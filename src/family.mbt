///|
/// A strongly typed 32-bit IPv4 address with zero heap allocation and native
/// bitwise operations.
pub struct Ipv4 {
  bits : UInt32
}

///|
/// Construct an IPv4 address from its four octets.
pub fn Ipv4::new(a : Byte, b : Byte, c : Byte, d : Byte) -> Ipv4 {
  let v = (a.to_uint() << 24) |
    (b.to_uint() << 16) |
    (c.to_uint() << 8) |
    d.to_uint()
  Ipv4::{ bits: v, }
}

///|
/// Construct an IPv4 address from a 32-bit unsigned integer (host order).
pub fn Ipv4::of_u32(value : UInt32) -> Ipv4 {
  Ipv4::{ bits: value, }
}

///|
/// Return the 32-bit unsigned integer value of this IPv4 address.
pub fn Ipv4::to_u32(self : Ipv4) -> UInt32 {
  self.bits
}

///|
/// Return the four octets in network order.
pub fn Ipv4::octets4(self : Ipv4) -> (Byte, Byte, Byte, Byte) {
  (
    ((self.bits >> 24) & 0xFFU).to_byte(),
    ((self.bits >> 16) & 0xFFU).to_byte(),
    ((self.bits >> 8) & 0xFFU).to_byte(),
    (self.bits & 0xFFU).to_byte(),
  )
}

///|
/// Widen to the polymorphic `Addr`.
pub fn Ipv4::to_addr(self : Ipv4) -> Addr {
  addr_of_u32(self.bits.to_uint64())
}

///|
/// Narrow an `Addr` to `Ipv4`, or `None` if it is IPv6.
pub fn Ipv4::from_addr(addr : Addr) -> Ipv4? {
  if addr.v4 {
    Some(Ipv4::{ bits: addr.lo.to_uint(), })
  } else {
    None
  }
}

///|
/// Project an `Addr` to `Ipv4` if it is IPv4.
pub fn Addr::to_v4(self : Addr) -> Ipv4? {
  Ipv4::from_addr(self)
}

///|
/// Return the four octets of an IPv4 `Addr`, or `None` for IPv6.
pub fn Addr::octets4(self : Addr) -> (Byte, Byte, Byte, Byte)? {
  match self.to_v4() {
    Some(v) => Some(v.octets4())
    None => None
  }
}

///|
/// Parse a strict dotted-decimal IPv4 address.
#callsite(autofill(loc))
pub fn Ipv4::parse(text : StringView, loc~ : SourceLoc) -> Ipv4 raise Refused {
  let _ = loc
  let addr = Addr::parse(text)
  if !addr.v4 {
    raise Refused::Family
  }
  Ipv4::{ bits: addr.lo.to_uint(), }
}

///|
/// Bitwise complement of an IPv4 address.
pub fn Ipv4::lnot(self : Ipv4) -> Ipv4 {
  Ipv4::{ bits: UInt32::lnot(self.bits), }
}

///|
pub impl BitAnd for Ipv4 with fn land(self, other) {
  Ipv4::{ bits: self.bits & other.bits, }
}

///|
pub impl BitOr for Ipv4 with fn lor(self, other) {
  Ipv4::{ bits: self.bits | other.bits, }
}

///|
pub impl BitXOr for Ipv4 with fn lxor(self, other) {
  Ipv4::{ bits: self.bits ^ other.bits, }
}

///|
pub impl Eq for Ipv4 with fn equal(self, other) {
  self.bits == other.bits
}

///|
pub extend Ipv4 with Eq::{equal, not_equal}

///|
pub impl Compare for Ipv4 with fn compare(self, other) {
  self.bits.compare(other.bits)
}

///|
pub extend Ipv4 with Compare::{compare, lt, gt, le, ge}

///|
pub impl Hash for Ipv4 with fn hash_combine(self, hasher) {
  Hash::hash_combine(self.bits, hasher)
}

///|
pub extend Ipv4 with Hash::{hash, hash_combine}

///|
pub impl Show for Ipv4 with fn to_string(self) {
  self.to_addr().to_string()
}

///|
pub extend Ipv4 with Show::{to_string, output}

///|
pub impl Debug for Ipv4 with fn to_repr(self) {
  Repr::Repr(self.to_string())
}

///|
pub extend Ipv4 with @debug.Debug::{to_repr}

///|
/// Serialize this IPv4 address as a dotted-decimal JSON string.
pub impl ToJson for Ipv4 with fn to_json(self) {
  Json::string(self.to_string())
}

///|
pub extend Ipv4 with ToJson::{to_json}

///|
pub impl @json.FromJson for Ipv4 with fn from_json(json, path) {
  match json {
    String(s) =>
      Ipv4::parse(s) catch {
        err => raise @json.JsonDecodeError((path, err.to_string()))
      }
    _ => raise @json.JsonDecodeError((path, "Ipv4::from_json: expected string"))
  }
}

///|
/// A strongly typed 128-bit IPv6 address with optional RFC 4007 zone and
/// native bitwise operations.
pub struct Ipv6 {
  hi : UInt64
  lo : UInt64
  zone : String?
}

///|
/// Construct an IPv6 address from its high and low 64-bit words.
pub fn Ipv6::new(hi : UInt64, lo : UInt64, zone~ : String? = None) -> Ipv6 {
  Ipv6::{ hi, lo, zone, }
}

///|
/// Construct an IPv6 address from eight 16-bit segments.
pub fn Ipv6::of_segments(
  a : UInt16,
  b : UInt16,
  c : UInt16,
  d : UInt16,
  e : UInt16,
  f : UInt16,
  g : UInt16,
  h : UInt16,
) -> Ipv6 {
  let hi = (a.to_uint64() << 48) |
    (b.to_uint64() << 32) |
    (c.to_uint64() << 16) |
    d.to_uint64()
  let lo = (e.to_uint64() << 48) |
    (f.to_uint64() << 32) |
    (g.to_uint64() << 16) |
    h.to_uint64()
  Ipv6::{ hi, lo, zone: None, }
}

///|
/// Return the eight 16-bit segments of this IPv6 address.
pub fn Ipv6::segments8(
  self : Ipv6,
) -> (UInt16, UInt16, UInt16, UInt16, UInt16, UInt16, UInt16, UInt16) {
  (
    ((self.hi >> 48) & 0xFFFFUL).to_uint16(),
    ((self.hi >> 32) & 0xFFFFUL).to_uint16(),
    ((self.hi >> 16) & 0xFFFFUL).to_uint16(),
    (self.hi & 0xFFFFUL).to_uint16(),
    ((self.lo >> 48) & 0xFFFFUL).to_uint16(),
    ((self.lo >> 32) & 0xFFFFUL).to_uint16(),
    ((self.lo >> 16) & 0xFFFFUL).to_uint16(),
    (self.lo & 0xFFFFUL).to_uint16(),
  )
}

///|
/// Return the 16 network-order bytes of this IPv6 address.
pub fn Ipv6::octets16(self : Ipv6) -> Bytes {
  self.to_addr().encode()
}

///|
/// The RFC 4007 zone name, if present.
pub fn Ipv6::zone(self : Ipv6) -> String? {
  self.zone
}

///|
/// Return the same IPv6 address with a different zone.
pub fn Ipv6::with_zone(self : Ipv6, zone : String?) -> Ipv6 {
  Ipv6::{ hi: self.hi, lo: self.lo, zone, }
}

///|
/// Widen to the polymorphic `Addr`.
pub fn Ipv6::to_addr(self : Ipv6) -> Addr {
  make_addr(self.hi, self.lo, false, self.zone)
}

///|
/// Narrow an `Addr` to `Ipv6`, or `None` if it is IPv4.
pub fn Ipv6::from_addr(addr : Addr) -> Ipv6? {
  if addr.v4 {
    None
  } else {
    Some(Ipv6::{ hi: addr.hi, lo: addr.lo, zone: addr.zone, })
  }
}

///|
/// Project an `Addr` to `Ipv6` if it is IPv6.
pub fn Addr::to_v6(self : Addr) -> Ipv6? {
  Ipv6::from_addr(self)
}

///|
/// Return the 16 network-order bytes of an IPv6 `Addr`, or `None` for IPv4.
pub fn Addr::octets16(self : Addr) -> Bytes? {
  if self.v4 {
    None
  } else {
    Some(self.encode())
  }
}

///|
/// Return the eight 16-bit segments of an IPv6 `Addr`, or `None` for IPv4.
pub fn Addr::segments8(
  self : Addr,
) -> (UInt16, UInt16, UInt16, UInt16, UInt16, UInt16, UInt16, UInt16)? {
  match self.to_v6() {
    Some(v) => Some(v.segments8())
    None => None
  }
}

///|
/// Parse an IPv6 literal with optional `%zone`.
#callsite(autofill(loc))
pub fn Ipv6::parse(text : StringView, loc~ : SourceLoc) -> Ipv6 raise Refused {
  let _ = loc
  let addr = Addr::parse(text)
  if addr.v4 {
    raise Refused::Family
  }
  Ipv6::{ hi: addr.hi, lo: addr.lo, zone: addr.zone, }
}

///|
/// Bitwise complement of an IPv6 address (zone is dropped).
pub fn Ipv6::lnot(self : Ipv6) -> Ipv6 {
  Ipv6::{ hi: UInt64::lnot(self.hi), lo: UInt64::lnot(self.lo), zone: None, }
}

///|
pub impl BitAnd for Ipv6 with fn land(self, other) {
  Ipv6::{ hi: self.hi & other.hi, lo: self.lo & other.lo, zone: None, }
}

///|
pub impl BitOr for Ipv6 with fn lor(self, other) {
  Ipv6::{ hi: self.hi | other.hi, lo: self.lo | other.lo, zone: None, }
}

///|
pub impl BitXOr for Ipv6 with fn lxor(self, other) {
  Ipv6::{ hi: self.hi ^ other.hi, lo: self.lo ^ other.lo, zone: None, }
}

///|
pub impl Eq for Ipv6 with fn equal(self, other) {
  self.hi == other.hi && self.lo == other.lo && self.zone == other.zone
}

///|
pub extend Ipv6 with Eq::{equal, not_equal}

///|
pub impl Compare for Ipv6 with fn compare(self, other) {
  self.to_addr().compare(other.to_addr())
}

///|
pub extend Ipv6 with Compare::{compare, lt, gt, le, ge}

///|
pub impl Hash for Ipv6 with fn hash_combine(self, hasher) {
  Hash::hash_combine(self.hi, hasher)
  Hash::hash_combine(self.lo, hasher)
  Hash::hash_combine(self.zone, hasher)
}

///|
pub extend Ipv6 with Hash::{hash, hash_combine}

///|
pub impl Show for Ipv6 with fn to_string(self) {
  self.to_addr().to_string()
}

///|
pub extend Ipv6 with Show::{to_string, output}

///|
pub impl Debug for Ipv6 with fn to_repr(self) {
  Repr::Repr(self.to_string())
}

///|
pub extend Ipv6 with @debug.Debug::{to_repr}

///|
/// Serialize this IPv6 address as an RFC 5952 JSON string.
pub impl ToJson for Ipv6 with fn to_json(self) {
  Json::string(self.to_string())
}

///|
pub extend Ipv6 with ToJson::{to_json}

///|
pub impl @json.FromJson for Ipv6 with fn from_json(json, path) {
  match json {
    String(s) =>
      Ipv6::parse(s) catch {
        err => raise @json.JsonDecodeError((path, err.to_string()))
      }
    _ => raise @json.JsonDecodeError((path, "Ipv6::from_json: expected string"))
  }
}

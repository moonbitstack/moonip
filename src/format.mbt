///|
fn decimal_octets(value : UInt64) -> String {
  let a = (value >> 24) & 0xFFUL
  let b = (value >> 16) & 0xFFUL
  let c = (value >> 8) & 0xFFUL
  let d = value & 0xFFUL
  a.to_int().to_string() +
  "." +
  b.to_int().to_string() +
  "." +
  c.to_int().to_string() +
  "." +
  d.to_int().to_string()
}

///|
/// One 16-bit group in lower-case hexadecimal, without leading zeros.
fn hex_group(value : Int32) -> String {
  let digits = "0123456789abcdef"
  let mut out = ""
  let mut started = false
  let mut shift = 12
  while shift >= 0 {
    let nibble = (value >> shift) & 0xF
    if nibble != 0 || started || shift == 0 {
      started = true
      out = out + digits.get_char(nibble).unwrap().to_string()
    }
    shift = shift - 4
  }
  out
}

///|
/// One 16-bit group as exactly four lower-case hexadecimal digits.
fn hex_group_fixed(value : Int32) -> String {
  let digits = "0123456789abcdef"
  let mut out = ""
  let mut shift = 12
  while shift >= 0 {
    out = out + digits.get_char((value >> shift) & 0xF).unwrap().to_string()
    shift = shift - 4
  }
  out
}

///|
fn groups_of(addr : Addr) -> Array[Int32] {
  [
    ((addr.hi >> 48) & 0xFFFFUL).to_int(),
    ((addr.hi >> 32) & 0xFFFFUL).to_int(),
    ((addr.hi >> 16) & 0xFFFFUL).to_int(),
    (addr.hi & 0xFFFFUL).to_int(),
    ((addr.lo >> 48) & 0xFFFFUL).to_int(),
    ((addr.lo >> 32) & 0xFFFFUL).to_int(),
    ((addr.lo >> 16) & 0xFFFFUL).to_int(),
    (addr.lo & 0xFFFFUL).to_int(),
  ]
}

///|
/// The longest run of two or more zero groups, leftmost when two runs tie, as
/// RFC 5952 section 4.2 asks. Returns (start, length), length 0 for no run.
fn zero_run(groups : Array[Int32], count : Int32) -> (Int32, Int32) {
  let mut best_start = 0
  let mut best = 0
  let mut i = 0
  while i < count {
    if groups[i] == 0 {
      let start = i
      while i < count && groups[i] == 0 {
        i = i + 1
      }
      if i - start > best {
        best = i - start
        best_start = start
      }
    } else {
      i = i + 1
    }
  }
  if best < 2 {
    (0, 0)
  } else {
    (best_start, best)
  }
}

///|
/// The text form of the address, in the canonical shape of RFC 5952: lower-case
/// hexadecimal, no leading zeros in a group, the longest run of zero groups
/// replaced by `::`, and an IPv4-mapped address written with its four dotted
/// decimal fields at the end.
///
/// ```mbt check
/// test {
///   assert_eq(
///     @moonip.Addr::parse("2001:0DB8:0000:0000:0000:0000:0000:0001").to_string(),
///     "2001:db8::1",
///   )
///   assert_eq(
///     @moonip.Addr::parse("::ffff:192.0.2.1").to_string(),
///     "::ffff:192.0.2.1",
///   )
/// }
/// ```
pub impl Show for Addr with fn to_string(self) {
  if self.v4 {
    return decimal_octets(u32_of(self))
  }
  let mapped = self.is_v4_mapped()
  let count = if mapped { 6 } else { 8 }
  let groups = groups_of(self)
  let (run_start, run_length) = zero_run(groups, count)
  let mut out = ""
  let mut i = 0
  while i < count {
    if run_length > 0 && i == run_start {
      out = out + "::"
      i = i + run_length
    } else {
      if i > 0 && !(run_length > 0 && i == run_start + run_length) {
        out = out + ":"
      }
      out = out + hex_group(groups[i])
      i = i + 1
    }
  }
  if mapped {
    out = out + ":" + decimal_octets(self.lo & 0xFFFF_FFFFUL)
  }
  match self.zone {
    None => out
    Some(name) => out + "%" + name
  }
}

///|
pub extend Addr with Show::{to_string, output}

///|
/// Every group written out in full, four hexadecimal digits each, with nothing
/// compressed. Handy for anything that compares text rather than reads it: two
/// addresses are equal exactly when their exploded forms are.
///
/// ```mbt check
/// test {
///   assert_eq(
///     @moonip.Addr::parse("2001:db8::1").exploded(),
///     "2001:0db8:0000:0000:0000:0000:0000:0001",
///   )
/// }
/// ```
pub fn Addr::exploded(self : Addr) -> String {
  if self.v4 {
    return decimal_octets(u32_of(self))
  }
  let groups = groups_of(self)
  let count = if self.is_v4_mapped() { 6 } else { 8 }
  let mut out = ""
  let mut i = 0
  while i < count {
    if i > 0 {
      out = out + ":"
    }
    out = out + hex_group_fixed(groups[i])
    i = i + 1
  }
  if self.is_v4_mapped() {
    out = out + ":" + decimal_octets(self.lo & 0xFFFF_FFFFUL)
  }
  out
}

///|
/// The name this address has in the reverse DNS tree: `4.3.2.1.in-addr.arpa` for
/// IPv4, and the thirty-two nibbles of the address in reverse order under
/// `ip6.arpa` for IPv6 (RFC 3596).
///
/// ```mbt check
/// test {
///   assert_eq(
///     @moonip.Addr::parse("192.0.2.1").reverse_pointer(),
///     "1.2.0.192.in-addr.arpa",
///   )
///   assert_eq(
///     @moonip.Addr::parse("::1").reverse_pointer(),
///     "1.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.ip6.arpa",
///   )
/// }
/// ```
pub fn Addr::reverse_pointer(self : Addr) -> String {
  let digits = "0123456789abcdef"
  if self.v4 {
    let value = u32_of(self)
    let mut out = ""
    for shift in [0, 8, 16, 24] {
      out = out + ((value >> shift) & 0xFFUL).to_int().to_string() + "."
    }
    out + "in-addr.arpa"
  } else {
    let mut out = ""
    let groups = groups_of(self)
    let mut i = 7
    while i >= 0 {
      let mut shift = 0
      while shift < 16 {
        out = out +
          digits.get_char((groups[i] >> shift) & 0xF).unwrap().to_string() +
          "."
        shift = shift + 4
      }
      i = i - 1
    }
    out + "ip6.arpa"
  }
}

///|
/// Serialize this address as its canonical RFC 5952 JSON string.
pub impl ToJson for Addr with fn to_json(self) {
  Json::string(self.to_string())
}

///|
pub extend Addr with ToJson::{to_json}

///|
pub impl @json.FromJson for Addr with fn from_json(json, path) {
  match json {
    String(s) =>
      Addr::parse(s) catch {
        err => raise @json.JsonDecodeError((path, err.to_string()))
      }
    _ => raise @json.JsonDecodeError((path, "Addr::from_json: expected string"))
  }
}

///|
/// Serialize this prefix as its CIDR JSON string.
pub impl ToJson for Prefix with fn to_json(self) {
  Json::string(self.to_string())
}

///|
pub extend Prefix with ToJson::{to_json}

///|
pub impl @json.FromJson for Prefix with fn from_json(json, path) {
  match json {
    String(s) =>
      Prefix::parse(s, strict=false) catch {
        err => raise @json.JsonDecodeError((path, err.to_string()))
      }
    _ =>
      raise @json.JsonDecodeError((path, "Prefix::from_json: expected string"))
  }
}

///|
/// Serialize this address-port pair as a JSON string.
pub impl ToJson for AddrPort with fn to_json(self) {
  Json::string(self.to_string())
}

///|
pub extend AddrPort with ToJson::{to_json}

///|
pub impl @json.FromJson for AddrPort with fn from_json(json, path) {
  match json {
    String(s) =>
      AddrPort::parse(s) catch {
        err => raise @json.JsonDecodeError((path, err.to_string()))
      }
    _ =>
      raise @json.JsonDecodeError(
        (path, "AddrPort::from_json: expected string"),
      )
  }
}

///|
/// The RFC 6052 Well-Known Prefix `64:ff9b::/96` for NAT64/DNS64 translation.
pub let nat64_wkp : Prefix = make_prefix(
  make_addr(0x0064_FF9B_0000_0000UL, 0UL, false, None),
  96,
)

///|
fn valid_nat64_len(plen : Int32) -> Bool {
  plen == 32 ||
  plen == 40 ||
  plen == 48 ||
  plen == 56 ||
  plen == 64 ||
  plen == 96
}

///|
/// Embed an IPv4 address into an IPv6 NAT64 prefix according to RFC 6052 §2.2.
///
/// Supported prefix lengths are `/32`, `/40`, `/48`, `/56`, `/64`, and `/96`.
/// The reserved `u` octet (bits 64..71) is always zeroed as required.
pub fn embed_v4(prefix : Prefix, v4 : Addr) -> Addr raise Refused {
  if !prefix.net.is_v6() || !v4.is_v4() {
    raise Refused::Family
  }
  if !valid_nat64_len(prefix.plen) {
    raise Refused::OutOfRange(limit=96, got=prefix.plen)
  }
  let p = prefix.masked()
  let ip = u32_of(v4)
  let (hi, lo) = match prefix.plen {
    32 => ((p.net.hi & 0xFFFF_FFFF_0000_0000UL) | ip, 0UL)
    40 =>
      ((p.net.hi & 0xFFFF_FFFF_FF00_0000UL) | (ip >> 8), (ip & 0xFFUL) << 48)
    48 =>
      ((p.net.hi & 0xFFFF_FFFF_FFFF_0000UL) | (ip >> 16), (ip & 0xFFFFUL) << 40)
    56 =>
      (
        (p.net.hi & 0xFFFF_FFFF_FFFF_FF00UL) | (ip >> 24),
        (ip & 0xFF_FFFFUL) << 32,
      )
    64 => (p.net.hi, ip << 24)
    _ => (p.net.hi, (p.net.lo & 0xFFFF_FFFF_0000_0000UL) | ip)
  }
  make_addr(hi, lo, false, None)
}

///|
/// Extract an embedded IPv4 address from a NAT64 IPv6 address according to
/// RFC 6052 §2.2 for the given prefix length (`/32`, `/40`, `/48`, `/56`, `/64`,
/// or `/96`).
pub fn extract_v4(addr : Addr, prefix_len : Int32) -> Addr raise Refused {
  if !addr.is_v6() {
    raise Refused::Family
  }
  if !valid_nat64_len(prefix_len) {
    raise Refused::OutOfRange(limit=96, got=prefix_len)
  }
  let ip = match prefix_len {
    32 => addr.hi & 0xFFFF_FFFFUL
    40 => ((addr.hi & 0xFF_FFFFUL) << 8) | ((addr.lo >> 48) & 0xFFUL)
    48 => ((addr.hi & 0xFFFFUL) << 16) | ((addr.lo >> 40) & 0xFFFFUL)
    56 => ((addr.hi & 0xFFUL) << 24) | ((addr.lo >> 32) & 0xFF_FFFFUL)
    64 => (addr.lo >> 24) & 0xFFFF_FFFFUL
    _ => addr.lo & 0xFFFF_FFFFUL
  }
  addr_of_u32(ip)
}

///|
/// Derive a 64-bit Modified EUI-64 interface identifier from a 6-byte IEEE 802
/// MAC address per RFC 4291 Appendix A (flips the universal/local bit and
/// inserts `0xfffe`).
pub fn eui64(mac : BytesView) -> UInt64 raise Refused {
  if mac.length() != 6 {
    raise Refused::Length(want=6, got=mac.length())
  }
  let b0 = (mac.at(0) ^ b'\x02').to_uint64()
  let b1 = mac.at(1).to_uint64()
  let b2 = mac.at(2).to_uint64()
  let b3 = mac.at(3).to_uint64()
  let b4 = mac.at(4).to_uint64()
  let b5 = mac.at(5).to_uint64()
  (b0 << 56) |
  (b1 << 48) |
  (b2 << 40) |
  (0xFFUL << 32) |
  (0xFEUL << 24) |
  (b3 << 16) |
  (b4 << 8) |
  b5
}

///|
/// Combine an IPv6 `/64` prefix with a Modified EUI-64 interface identifier
/// derived from a 6-byte MAC address.
pub fn eui64_addr(prefix : Prefix, mac : BytesView) -> Addr raise Refused {
  if !prefix.net.is_v6() {
    raise Refused::Family
  }
  if prefix.plen != 64 {
    raise Refused::OutOfRange(limit=64, got=prefix.plen)
  }
  let p = prefix.masked()
  let iid = eui64(mac)
  make_addr(p.net.hi, iid, false, None)
}

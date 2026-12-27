///|
test "ipv4 typed ops and json" {
  let a = Ipv4::new(b'\xc0', b'\x00', b'\x02', b'\x01')
  let mask = Ipv4::of_u32(0xFFFF_FF00U)
  assert_eq((a & mask).to_string(), "192.0.2.0")
  assert_eq((a | mask.lnot()).to_string(), "192.0.2.255")
  assert_eq((a ^ Ipv4::of_u32(0x0000_00FFU)).to_string(), "192.0.2.254")
  assert_eq(a.octets4(), (b'\xc0', b'\x00', b'\x02', b'\x01'))
  assert_eq(a.to_u32(), 0xC000_0201U)
  let addr = a.to_addr()
  assert_eq(addr.to_v4(), Some(a))
  assert_eq(addr.octets4(), Some((b'\xc0', b'\x00', b'\x02', b'\x01')))
  assert_eq(addr.to_v6(), None)
  let parsed = Ipv4::parse("10.20.30.40")
  assert_eq(parsed.to_string(), "10.20.30.40")
  let j = a.to_json()
  let back : Ipv4 = @json.from_json(j)
  assert_eq(back, a)
}

///|
test "ipv6 typed ops and json" {
  let a = Ipv6::of_segments(0x2001, 0x0db8, 0, 0, 0, 0, 0, 1)
  assert_eq(a.to_string(), "2001:db8::1")
  assert_eq(a.segments8(), (0x2001, 0x0db8, 0, 0, 0, 0, 0, 1))
  assert_eq(a.octets16().length(), 16)
  let mask = Ipv6::new(0xFFFF_FFFF_0000_0000UL, 0UL)
  assert_eq((a & mask).to_string(), "2001:db8::")
  assert_eq((a | Ipv6::new(0UL, 0xFFUL)).to_string(), "2001:db8::ff")
  assert_eq((a ^ Ipv6::new(0UL, 1UL)).to_string(), "2001:db8::")
  let addr = a.with_zone(Some("eth0")).to_addr()
  assert_eq(addr.to_v6().unwrap().zone(), Some("eth0"))
  assert_eq(addr.octets16().unwrap().length(), 16)
  assert_eq(addr.to_v4(), None)
  let j = a.to_json()
  let back : Ipv6 = @json.from_json(j)
  assert_eq(back, a)
}

///|
test "addr prefix addrport json and packet io" {
  let addr = Addr::parse("2001:db8::42")
  let addr_back : Addr = @json.from_json(addr.to_json())
  assert_eq(addr_back, addr)
  let pref = Prefix::parse("192.0.2.0/24")
  let pref_back : Prefix = @json.from_json(pref.to_json())
  assert_eq(pref_back, pref)
  let ep = AddrPort::parse("[::1]:8443")
  let ep_back : AddrPort = @json.from_json(ep.to_json())
  assert_eq(ep_back, ep)
  let buf = FixedArray::make(24, b'\x00')
  let v4 = Addr::parse("198.51.100.7")
  v4.write_into(buf, offset=2)
  assert_eq(
    Addr::decode_at(Bytes::from_array(buf[:])[:], offset=2, v4=true),
    v4,
  )
  addr.write_into(buf, offset=8)
  assert_eq(
    Addr::decode_at(Bytes::from_array(buf[:])[:], offset=8, v4=false),
    addr,
  )
}

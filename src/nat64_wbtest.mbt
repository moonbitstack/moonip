///|
test "rfc 6052 section 2.4 vectors" {
  let v4 = Addr::parse("192.0.2.33")
  let cases : Array[(String, Int32, String)] = [
    ("2001:db8::/32", 32, "2001:db8:c000:221::"),
    ("2001:db8:100::/40", 40, "2001:db8:1c0:2:21::"),
    ("2001:db8:122::/48", 48, "2001:db8:122:c000:2:2100::"),
    ("2001:db8:122:300::/56", 56, "2001:db8:122:3c0:0:221::"),
    ("2001:db8:122:344::/64", 64, "2001:db8:122:344:c0:2:2100::"),
    ("2001:db8:122:344::/96", 96, "2001:db8:122:344::192.0.2.33"),
    ("64:ff9b::/96", 96, "64:ff9b::c000:221"),
  ]
  for case in cases {
    let (prefix_str, plen, expected_str) = case
    let prefix = Prefix::parse(prefix_str)
    let embedded = embed_v4(prefix, v4)
    let expected = Addr::parse(expected_str)
    assert_eq(embedded, expected)
    assert_eq(extract_v4(embedded, plen), v4)
  }
  assert_eq(embed_v4(nat64_wkp, v4), Addr::parse("64:ff9b::192.0.2.33"))
}

///|
test "rfc 4291 modified eui64" {
  let mac : Bytes = [b'\x00', b'\x1b', b'\x63', b'\x84', b'\x45', b'\xe6']
  assert_eq(eui64(mac[:]), 0x021B_63FF_FE84_45E6UL)
  let addr = eui64_addr(Prefix::parse("fe80::/64"), mac[:])
  assert_eq(addr.to_string(), "fe80::21b:63ff:fe84:45e6")
}

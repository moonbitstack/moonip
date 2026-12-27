///|
test "ipset algebra and complement involution" {
  let a = @trie.IpSet::from_prefixes([
    @moonip.Prefix::parse("192.0.2.0/25"),
    @moonip.Prefix::parse("192.0.2.128/25"),
  ])
  assert_eq(a.len(), 1)
  assert_eq(a.to_array()[0].to_string(), "192.0.2.0/24")
  assert_true(a[@moonip.Addr::parse("192.0.2.42")])
  assert_false(a[@moonip.Addr::parse("192.0.3.1")])
  assert_true(a.contains_prefix(@moonip.Prefix::parse("192.0.2.128/26")))
  let b = @trie.IpSet::from_prefixes([
    @moonip.Prefix::parse("192.0.2.128/25"),
    @moonip.Prefix::parse("198.51.100.0/24"),
  ])
  let u = a | b
  assert_true(u[@moonip.Addr::parse("192.0.2.1")])
  assert_true(u[@moonip.Addr::parse("198.51.100.1")])
  let i = a & b
  assert_eq(i.len(), 1)
  assert_eq(i.to_array()[0].to_string(), "192.0.2.128/25")
  let d = a - b
  assert_eq(d.len(), 1)
  assert_eq(d.to_array()[0].to_string(), "192.0.2.0/25")
  assert_eq(a.complement().complement(), a)
  a.remove_addr(@moonip.Addr::parse("192.0.2.1"))
  assert_false(a[@moonip.Addr::parse("192.0.2.1")])
  assert_true(a[@moonip.Addr::parse("192.0.2.2")])
}

///|
test "iptable and frozen lpm differential" {
  let tbl : @trie.IpTable[String] = @trie.IpTable::new()
  let routes : Array[(String, String)] = [
    ("0.0.0.0/0", "default"),
    ("10.0.0.0/8", "ten"),
    ("10.1.0.0/16", "ten-one"),
    ("10.1.2.0/24", "ten-one-two"),
    ("10.1.2.128/25", "ten-one-two-hi"),
    ("192.0.2.0/24", "doc"),
    ("192.0.2.1/32", "host"),
    ("2001:db8::/32", "v6-doc"),
    ("2001:db8:1::/48", "v6-sub"),
  ]
  for r in routes {
    assert_eq(tbl.insert(@moonip.Prefix::parse(r.0), r.1), None)
  }
  assert_eq(tbl.len(), routes.length())
  let frozen = tbl.freeze()
  let probes : Array[String] = [
    "8.8.8.8", "10.0.0.1", "10.1.9.9", "10.1.2.10", "10.1.2.200", "192.0.2.1", "192.0.2.2",
    "2001:db8::1", "2001:db8:1::9", "2001:db9::1",
  ]
  for p_str in probes {
    let addr = @moonip.Addr::parse(p_str)
    let mut brute : (@moonip.Prefix, String)? = None
    for r in routes {
      let pref = @moonip.Prefix::parse(r.0)
      if pref.contains(addr) {
        match brute {
          None => brute = Some((pref, r.1))
          Some((bp, _)) =>
            if pref.bits() > bp.bits() {
              brute = Some((pref, r.1))
            }
        }
      }
    }
    assert_eq(tbl[addr], brute)
    assert_eq(frozen[addr], brute)
  }
  assert_eq(
    tbl.shorter_prefixes(@moonip.Prefix::parse("10.1.2.128/25")).length(),
    5,
  )
  assert_eq(
    frozen.shorter_prefixes(@moonip.Prefix::parse("10.1.2.128/25")).length(),
    5,
  )
  assert_eq(
    tbl.longer_prefixes(@moonip.Prefix::parse("10.1.0.0/16")).length(),
    3,
  )
  assert_eq(
    frozen.longer_prefixes(@moonip.Prefix::parse("10.1.0.0/16")).length(),
    3,
  )
  assert_eq(
    tbl.remove(@moonip.Prefix::parse("10.1.2.0/24")),
    Some("ten-one-two"),
  )
  assert_eq(tbl.exact(@moonip.Prefix::parse("10.1.2.0/24")), None)
  assert_eq(
    frozen.exact(@moonip.Prefix::parse("10.1.2.0/24")),
    Some("ten-one-two"),
  )
}

///|
test "ipacl evaluation and shadow detection" {
  let acl : @trie.IpAcl[String] = @trie.IpAcl::new("drop")
  acl.push(
    @trie.AclRule::new(
      "allow-net",
      src=Some(@moonip.IpRange::parse("10.0.0.0/8")),
      dst_port=@trie.PortRange::new(80, 443),
      proto=Some(b'\x06'),
    ),
  )
  acl.push(
    @trie.AclRule::new(
      "allow-sub",
      src=Some(@moonip.IpRange::parse("10.1.0.0/16")),
      dst_port=@trie.PortRange::single(443),
      proto=Some(b'\x06'),
    ),
  )
  acl.push(
    @trie.AclRule::new(
      "allow-udp",
      src=Some(@moonip.IpRange::parse("10.1.0.0/16")),
      dst_port=@trie.PortRange::single(53),
      proto=Some(b'\x11'),
    ),
  )
  let shadows = acl.find_shadowed_rules()
  assert_eq(shadows, [(0, 1)])
  assert_eq(
    acl.evaluate(
      @moonip.Addr::parse("10.1.2.3"),
      @moonip.Addr::parse("1.1.1.1"),
      dst_port=443,
      proto=Some(b'\x06'),
    ),
    "allow-net",
  )
  assert_eq(
    acl.evaluate(
      @moonip.Addr::parse("192.0.2.1"),
      @moonip.Addr::parse("1.1.1.1"),
      dst_port=443,
      proto=Some(b'\x06'),
    ),
    "drop",
  )
}

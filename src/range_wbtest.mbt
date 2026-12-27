///|
test "ip range basics and prefixes" {
  let r = IpRange::parse("192.0.2.0-192.0.2.130")
  assert_true(r.is_v4())
  assert_false(r.is_v6())
  assert_eq(r.size(), Some(131UL))
  assert_true(r.contains(Addr::parse("192.0.2.0")))
  assert_true(r.contains(Addr::parse("192.0.2.130")))
  assert_false(r.contains(Addr::parse("192.0.2.131")))
  let prefixes = r.to_prefixes()
  assert_eq(prefixes.length(), 3)
  let mut total = 0UL
  for p in prefixes {
    total = total + p.num_addresses().unwrap()
  }
  assert_eq(total, 131UL)
  let j = r.to_json()
  let back : IpRange = @json.from_json(j)
  assert_eq(back, r)
}

///|
test "ip range merge collapse and iter" {
  let a = IpRange::parse("10.0.0.1-10.0.0.3")
  let b = IpRange::parse("10.0.0.4-10.0.0.6")
  let c = IpRange::parse("10.0.0.10-10.0.0.10")
  assert_eq(a.iter().collect().length(), 3)
  assert_eq(a.merge(b), Some(IpRange::parse("10.0.0.1-10.0.0.6")))
  assert_eq(a.merge(c), None)
  let collapsed = collapse_ranges([c, b, a])
  assert_eq(collapsed.length(), 2)
  assert_eq(collapsed[0].to_string(), "10.0.0.1-10.0.0.6")
  assert_eq(collapsed[1].to_string(), "10.0.0.10")
  assert_true(collapsed[0].contains_range(a))
  assert_true(collapsed[0].overlaps(b))
  assert_false(collapsed[0].overlaps(c))
}

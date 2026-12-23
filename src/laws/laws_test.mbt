///|
test "moonip formal laws" {
  assert_eq(@laws.clamp_v4_prefix(-1), 0)
  assert_eq(@laws.clamp_v4_prefix(64), 32)
  assert_eq(@laws.clamp_v4_prefix(24), 24)
  assert_eq(@laws.clamp_v6_prefix(-1), 0)
  assert_eq(@laws.clamp_v6_prefix(200), 128)
  assert_eq(@laws.clamp_v6_prefix(64), 64)
  assert_eq(@laws.host_bits_v4(24), 8)
}

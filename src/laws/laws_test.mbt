///|
test "moonip formal laws" {
  assert_eq(@laws.clamp_v4_prefix(-1), 0)
  assert_eq(@laws.clamp_v4_prefix(64), 32)
  assert_eq(@laws.clamp_v4_prefix(24), 24)
  assert_eq(@laws.clamp_v6_prefix(-1), 0)
  assert_eq(@laws.clamp_v6_prefix(200), 128)
  assert_eq(@laws.clamp_v6_prefix(64), 64)
  assert_eq(@laws.host_bits_v4(24), 8)
  assert_eq(@laws.mask_v4_idempotent(500), 256)
  assert_eq(@laws.exclude_disjoint_v4(0, 15, 4, 7), 12)
  assert_eq(@laws.lpm_len_mono(16, 24), 24)
  assert_eq(@laws.range_card_pos(10, 15), 6)
  assert_eq(@laws.nat64_slice_roundtrip(100, 33, 256), 33)
}

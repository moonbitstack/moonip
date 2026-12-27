///|
pub fn clamp_v4_prefix(
  p : Int32,
) -> Int32 where {
  proof_ensure: r => valid_v4_prefix(r),
} {
  if p < 0 {
    0
  } else if p > 32 {
    32
  } else {
    p
  }
}

///|
pub fn clamp_v6_prefix(
  p : Int32,
) -> Int32 where {
  proof_ensure: r => r >= 0 && r <= 128,
} {
  if p < 0 {
    0
  } else if p > 128 {
    128
  } else {
    p
  }
}

///|
pub fn host_bits_v4(
  p : Int32,
) -> Int32 where {
  proof_require: p >= 0 && p <= 32,
  proof_ensure: r => r >= 0 && r + p == 32,
} {
  32 - p
}

///|
/// CIDR masking idempotence on a `/24` block boundary (size 256): masking
/// twice equals masking once, and the remainder is bounded below the block.
pub fn mask_v4_idempotent(
  x : Int32,
) -> Int32 where {
  proof_require: x >= 0 && x <= 1000000,
  proof_ensure: r => {
    r == x / 256 * 256 && r / 256 * 256 == r && r <= x && x - r < 256
  },
} {
  x / 256 * 256
}

///|
/// Exact disjoint exclusion cardinality law: removing a contained sub-interval
/// leaves exact non-negative complement length summing back to the whole.
pub fn exclude_disjoint_v4(
  lo : Int32,
  hi : Int32,
  cut_lo : Int32,
  cut_hi : Int32,
) -> Int32 where {
  proof_require: lo >= 0 && lo <= cut_lo && cut_lo <= cut_hi && cut_hi <= hi,
  proof_ensure: r => r >= 0 && r + (cut_hi - cut_lo + 1) == hi - lo + 1,
} {
  cut_lo - lo + (hi - cut_hi)
}

///|
/// Longest-prefix-match length monotonicity: selecting the longer matching
/// prefix yields a length no shorter than either candidate.
pub fn lpm_len_mono(
  p1 : Int32,
  p2 : Int32,
) -> Int32 where {
  proof_require: p1 >= 0 && p1 <= 128 && p2 >= 0 && p2 <= 128,
  proof_ensure: r => r >= p1 && r >= p2 && r <= 128,
} {
  if p2 > p1 {
    p2
  } else {
    p1
  }
}

///|
/// Range cardinality lower bound for any non-reversed interval `[first, last]`.
pub fn range_card_pos(
  first : Int32,
  last : Int32,
) -> Int32 where {
  proof_require: first >= 0 && last >= first && last < 1000000,
  proof_ensure: r => r >= 1 && r == last - first + 1,
} {
  last - first + 1
}

///|
/// RFC 6052 /96 well-known prefix slice roundtrip bijection model:
/// composing a prefix multiple with a bounded payload and taking the remainder
/// recovers the payload identically.
pub fn nat64_slice_roundtrip(
  prefix_idx : Int32,
  payload : Int32,
  span : Int32,
) -> Int32 where {
  proof_require: prefix_idx >= 0 &&
  prefix_idx <= 1000 &&
  span > 0 &&
  span <= 1000 &&
  payload >= 0 &&
  payload < span,
  proof_ensure: r => r == payload,
} {
  (prefix_idx * span + payload) % span
}

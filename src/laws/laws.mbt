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

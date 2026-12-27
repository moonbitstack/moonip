///|
fn prefix_words(p : @moonip.Prefix) -> (UInt64, UInt64) {
  let m = p.masked()
  let a = m.addr()
  (a.hi, a.lo)
}

///|
fn bit_at(hi : UInt64, lo : UInt64, v4 : Bool, pos : Int32) -> Int32 {
  if v4 {
    ((lo >> (31 - pos)) & 1UL).to_int()
  } else if pos < 64 {
    ((hi >> (63 - pos)) & 1UL).to_int()
  } else {
    ((lo >> (127 - pos)) & 1UL).to_int()
  }
}

///|
fn clz64(x : UInt64) -> Int32 {
  if x == 0UL {
    return 64
  }
  let mut n = 0
  let mut v = x
  if (v & 0xFFFF_FFFF_0000_0000UL) == 0UL {
    n = n + 32
    v = v << 32
  }
  if (v & 0xFFFF_0000_0000_0000UL) == 0UL {
    n = n + 16
    v = v << 16
  }
  if (v & 0xFF00_0000_0000_0000UL) == 0UL {
    n = n + 8
    v = v << 8
  }
  if (v & 0xF000_0000_0000_0000UL) == 0UL {
    n = n + 4
    v = v << 4
  }
  if (v & 0xC000_0000_0000_0000UL) == 0UL {
    n = n + 2
    v = v << 2
  }
  if (v & 0x8000_0000_0000_0000UL) == 0UL {
    n = n + 1
  }
  n
}

///|
fn common_len(
  h1 : UInt64,
  l1 : UInt64,
  h2 : UInt64,
  l2 : UInt64,
  v4 : Bool,
  limit : Int32,
) -> Int32 {
  let c = if v4 {
    let diff = (l1 ^ l2) & 0xFFFF_FFFFUL
    if diff == 0UL {
      32
    } else {
      clz64(diff) - 32
    }
  } else {
    let dh = h1 ^ h2
    if dh != 0UL {
      clz64(dh)
    } else {
      let dl = l1 ^ l2
      if dl == 0UL {
        128
      } else {
        64 + clz64(dl)
      }
    }
  }
  if c < limit {
    c
  } else {
    limit
  }
}

///|
fn mask_pair(
  hi : UInt64,
  lo : UInt64,
  v4 : Bool,
  bits : Int32,
) -> (UInt64, UInt64) {
  if v4 {
    if bits <= 0 {
      (0UL, 0UL)
    } else if bits >= 32 {
      (0UL, lo & 0xFFFF_FFFFUL)
    } else {
      (0UL, lo & ((0xFFFF_FFFFUL << (32 - bits)) & 0xFFFF_FFFFUL))
    }
  } else if bits <= 0 {
    (0UL, 0UL)
  } else if bits <= 64 {
    let m = if bits == 64 {
      0xFFFF_FFFF_FFFF_FFFFUL
    } else {
      0xFFFF_FFFF_FFFF_FFFFUL << (64 - bits)
    }
    (hi & m, 0UL)
  } else if bits >= 128 {
    (hi, lo)
  } else {
    (hi, lo & (0xFFFF_FFFF_FFFF_FFFFUL << (128 - bits)))
  }
}

///|
fn make_prefix_from_words(
  hi : UInt64,
  lo : UInt64,
  v4 : Bool,
  plen : Int32,
) -> @moonip.Prefix {
  let addr = if v4 {
    @moonip.Addr::v4(
      ((lo >> 24) & 0xFFUL).to_byte(),
      ((lo >> 16) & 0xFFUL).to_byte(),
      ((lo >> 8) & 0xFFUL).to_byte(),
      (lo & 0xFFUL).to_byte(),
    )
  } else {
    @moonip.Addr::v6(hi, lo)
  }
  @moonip.Prefix::new(addr, plen) catch {
    _ => abort("unreachable prefix length")
  }
}

///|

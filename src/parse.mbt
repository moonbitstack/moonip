///|
/// The value of a hexadecimal digit, or -1 when the character is not one.
fn hex_value(c : Char) -> Int32 {
  let code = c.to_int()
  if code >= 48 && code <= 57 {
    code - 48
  } else if code >= 97 && code <= 102 {
    code - 87
  } else if code >= 65 && code <= 70 {
    code - 55
  } else {
    -1
  }
}

///|
/// The characters between two positions, both counted in characters. Views index
/// bytes, so a zone name with any character outside ASCII would otherwise be cut
/// in the wrong place.
fn string_between(text : StringView, start : Int32, end : Int32) -> String {
  let mut out = ""
  let mut i = start
  while i < end {
    out = out + text.get_char(i).unwrap().to_string()
    i = i + 1
  }
  out
}

///|
/// Four dotted decimal fields, ending exactly at `end`.
fn parse_v4_from(
  text : StringView,
  start : Int32,
  end : Int32,
) -> Addr raise Refused {
  let mut i = start
  let mut value = 0UL
  let mut field = 0
  while true {
    let field_start = i
    let mut number = 0
    while i < end {
      let c = text.get_char(i).unwrap()
      if c < '0' || c > '9' {
        break
      }
      if i - field_start == 3 {
        raise Refused::Malformed(at=i)
      }
      number = number * 10 + (c.to_int() - 48)
      i = i + 1
    }
    if i == field_start {
      raise Refused::Malformed(at=i)
    }
    if i - field_start > 1 && text.get_char(field_start).unwrap() == '0' {
      // A leading zero would read as octal to some resolvers, so it is refused
      // outright rather than guessed at.
      raise Refused::Malformed(at=field_start)
    }
    if number > 255 {
      raise Refused::OutOfRange(limit=255, got=number)
    }
    value = (value << 8) | number.to_uint64()
    field = field + 1
    if field == 4 {
      break
    }
    if i >= end || text.get_char(i).unwrap() != '.' {
      raise Refused::Malformed(at=i)
    }
    i = i + 1
  }
  if i != end {
    raise Refused::Malformed(at=i)
  }
  addr_of_u32(value)
}

///|
/// The hex groups of an IPv6 address, with one `::` allowed to stand for the run of
/// zero groups it replaces.
fn parse_v6_body(
  text : StringView,
  end : Int32,
) -> (UInt64, UInt64) raise Refused {
  let groups : Array[Int32] = []
  let mut i = 0
  let mut gap = -1
  if end >= 2 && text.get_char(0).unwrap() == ':' {
    if text.get_char(1).unwrap() != ':' {
      raise Refused::Malformed(at=0)
    }
    gap = 0
    i = 2
    if i >= end {
      return (0UL, 0UL)
    }
  }
  while i < end {
    let group_start = i
    let mut value = 0
    while i < end {
      let digit = hex_value(text.get_char(i).unwrap())
      if digit < 0 {
        break
      }
      if i - group_start == 4 {
        raise Refused::Malformed(at=i)
      }
      value = (value << 4) | digit
      i = i + 1
    }
    if i == group_start {
      raise Refused::Malformed(at=i)
    }
    if i < end && text.get_char(i).unwrap() == '.' {
      // The last two groups may be written as one dotted quad instead.
      if (gap < 0 && groups.length() != 6) || groups.length() > 6 {
        raise Refused::Malformed(at=group_start)
      }
      let quad = parse_v4_from(text, group_start, end)
      groups.push(((quad.lo >> 16) & 0xFFFFUL).to_int())
      groups.push((quad.lo & 0xFFFFUL).to_int())
      i = end
      break
    }
    groups.push(value)
    if i >= end {
      break
    }
    if text.get_char(i).unwrap() != ':' {
      raise Refused::Malformed(at=i)
    }
    i = i + 1
    if i >= end {
      raise Refused::Malformed(at=i - 1)
    }
    if text.get_char(i).unwrap() == ':' {
      if gap >= 0 {
        raise Refused::Malformed(at=i)
      }
      gap = groups.length()
      i = i + 1
      if i >= end {
        break
      }
    }
  }
  let parsed = groups.length()
  if gap < 0 {
    if parsed != 8 {
      raise Refused::Malformed(at=end)
    }
  } else if parsed > 7 {
    // `::` has to stand for at least one group of zeros, or it is not shorter.
    raise Refused::Malformed(at=end)
  }
  let padding = if gap < 0 { 0 } else { 8 - parsed }
  let full : Array[Int32] = []
  let mut k = 0
  while k < 8 {
    if gap >= 0 && k >= gap && k < gap + padding {
      full.push(0)
    } else if gap >= 0 && k >= gap + padding {
      full.push(groups[k - padding])
    } else {
      full.push(groups[k])
    }
    k = k + 1
  }
  let hi = (full[0].to_uint64() << 48) |
    (full[1].to_uint64() << 32) |
    (full[2].to_uint64() << 16) |
    full[3].to_uint64()
  let lo = (full[4].to_uint64() << 48) |
    (full[5].to_uint64() << 32) |
    (full[6].to_uint64() << 16) |
    full[7].to_uint64()
  (hi, lo)
}

///|
fn parse_v6_text(text : StringView, n : Int32) -> Addr raise Refused {
  let mut pct = -1
  let mut i = 0
  while i < n {
    if text.get_char(i).unwrap() == '%' {
      pct = i
      break
    }
    i = i + 1
  }
  let zone = if pct < 0 {
    None
  } else {
    if pct + 1 >= n {
      raise Refused::Malformed(at=pct + 1)
    }
    let mut j = pct + 1
    while j < n {
      if text.get_char(j).unwrap() == '%' {
        raise Refused::Malformed(at=j)
      }
      j = j + 1
    }
    Some(string_between(text, pct + 1, n))
  }
  let body_end = if pct < 0 { n } else { pct }
  let (hi, lo) = parse_v6_body(text, body_end)
  match zone {
    None => Addr::v6(hi, lo)
    Some(name) => Addr::v6(hi, lo).with_zone(Some(name))
  }
}

///|
/// Read an address out of its text form: four dotted decimal fields, or the colon
/// form of RFC 4291 with an optional `%zone`.
#callsite(autofill(loc))
pub fn Addr::parse(text : StringView, loc~ : SourceLoc) -> Addr raise Refused {
  let _ = loc
  let n = text.char_length()
  let mut i = 0
  while i < n {
    let c = text.get_char(i).unwrap()
    if c == '.' {
      return parse_v4_from(text, 0, n)
    } else if c == ':' {
      return parse_v6_text(text, n)
    } else if c == '%' {
      // A zone needs an address to sit on.
      raise Refused::Malformed(at=i)
    }
    i = i + 1
  }
  raise Refused::Malformed(at=0)
}

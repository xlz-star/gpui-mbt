///|
test "单字符簇仅在覆盖率提高时采用回退字体的字形" {
  let token = @moon_swash.Token::Token(
    '字',
    0U,
    1U,
    @moon_swash.CharInfo::from_char('字'),
    0U,
  )
  let parser = @moon_swash.Parser::Parser(Han, [token].iter())
  let cluster = @moon_swash.CharCluster::CharCluster()
  assert_true(parser.next(cluster))
  assert_true(cluster.map(_ => 0) is Discard)
  assert_true(cluster.map(_ => 23) is Complete)
  assert_true(cluster.map(_ => 37) is Discard)
  assert_eq(cluster.mapped_chars()[0].glyph_id(), (23).to_uint16())
}

///|
test "长文本中的组合音标与后继字符分属不同的簇" {
  let tokens = []
  let mut offset = 0U
  for ch in "abcdefghijklmnopqe\u{301}尾" {
    tokens.push(
      @moon_swash.Token::Token(
        ch,
        offset,
        1U,
        @moon_swash.CharInfo::from_char(ch),
        offset,
      ),
    )
    offset += 1U
  }
  let parser = @moon_swash.Parser::Parser(Latin, tokens.iter())
  let cluster = @moon_swash.CharCluster::CharCluster()
  for i in 0..<18 {
    assert_true(parser.next(cluster))
    assert_eq(cluster.range().start(), i.reinterpret_as_uint())
  }
  assert_eq(cluster.range().end(), 19U)
  assert_true(parser.next(cluster))
  assert_eq(cluster.range().start(), 19U)
  assert_eq(cluster.chars()[0].ch(), '尾')
  assert_false(parser.next(cluster))
}

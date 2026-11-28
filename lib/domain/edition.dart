/// 판 종류. 한 판에 여러 개를 함께 고를 수 있고, 아무것도 없으면 통상판이다.
///
/// 저장 값(code)은 바꾸지 않는다. 백업·기존 데이터가 이 값으로 읽힌다.
enum Edition {
  limited('limited', '한정판'),
  firstPress('firstPress', '초회판'),
  signed('signed', '사인반'),
  other('other', '기타');

  const Edition(this.code, this.label);

  final String code;
  final String label;

  /// 테두리 색을 고를 때의 우선순위(앞이 우선): 사인반 > 한정판 > 초회판 > 기타
  static const borderPriority = [signed, limited, firstPress, other];

  static Edition? fromCode(String code) {
    for (final e in values) {
      if (e.code == code) return e;
    }
    return null;
  }

  /// 저장된 코드 목록을 판 종류로 바꾼다. 모르는 값은 버리고 순서는 enum 순서로 맞춘다.
  static List<Edition> parseCodes(Iterable<dynamic> codes) {
    final found = codes.map((c) => fromCode(c.toString())).whereType<Edition>();
    return normalize(found);
  }

  /// 구버전 두 스위치를 판 종류로 옮긴다(한정판 → 한정판, 특이사항 → 기타)
  static List<Edition> fromLegacy({
    required bool isLimited,
    required bool isSpecial,
  }) => [if (isLimited) limited, if (isSpecial) other];

  /// 중복을 없애고 enum 순서로 정렬한 불변 목록
  static List<Edition> normalize(Iterable<Edition> editions) {
    final set = editions.toSet();
    return List.unmodifiable(values.where(set.contains));
  }

  /// 여러 종류 중 테두리에 쓸 한 가지. 통상판이면 null.
  static Edition? borderOf(Iterable<Edition> editions) {
    for (final e in borderPriority) {
      if (editions.contains(e)) return e;
    }
    return null;
  }

  /// 화면 표시용 이름(예: '초회판·사인반'). 통상판이면 빈 문자열.
  static String describe(Iterable<Edition> editions) =>
      normalize(editions).map((e) => e.label).join('·');
}

/// 음반 매체 네 가지. 같은 무게로 다룬다(PRD 4.7).
enum Medium {
  lp('LP', ['lp', 'vinyl']),
  cd('CD', ['cd']),
  dvd('DVD', ['dvd']),
  bluray('Blu-ray', ['blu-ray', 'bluray']);

  const Medium(this.label, this.aliases);

  final String label;

  /// 포맷 원문에 들어 있으면 이 매체로 보는 소문자 표기
  final List<String> aliases;

  /// 포맷 원문(예: 'Vinyl', '2xCD', 'Blu-ray')이 가리키는 매체. 모르면 null.
  static Medium? of(String format) {
    final lower = format.toLowerCase();
    for (final m in values) {
      if (m.aliases.any(lower.contains)) return m;
    }
    return null;
  }

  /// 포맷 목록에 들어 있는 매체(중복 없이 enum 순서).
  /// 'CD+Blu-ray'처럼 한 원문에 여러 매체가 있으면 모두 센다.
  static List<Medium> allOf(Iterable<String> formats) {
    final lowered = formats.map((f) => f.toLowerCase()).toList();
    return [
      for (final m in values)
        if (lowered.any((f) => m.aliases.any(f.contains))) m,
    ];
  }
}

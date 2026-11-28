/// 사용자가 이름을 붙여 만든 폴더. 앨범은 id로만 가리킨다(한 앨범이 여러 폴더에 속할 수 있음).
///
/// 앨범이 지워지면 폴더에는 id가 남지만 화면에는 보이지 않는다.
/// 삭제를 실행 취소하면 같은 id로 되살아나 폴더에도 다시 보인다.
class UserFolder {
  const UserFolder({
    required this.id,
    required this.name,
    required this.albumIds,
    required this.createdAt,
  });

  final String id;
  final String name;

  /// 넣은 순서대로의 앨범 id(중복 없음)
  final List<String> albumIds;
  final DateTime createdAt;

  UserFolder copyWith({String? name, List<String>? albumIds}) => UserFolder(
    id: id,
    name: name ?? this.name,
    albumIds: albumIds ?? this.albumIds,
    createdAt: createdAt,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'albumIds': albumIds,
    'createdAt': createdAt.toIso8601String(),
  };

  /// 저장소·백업 경계에서 형식을 검사한다. 필수 값이 없으면 예외로 건너뛰게 한다.
  factory UserFolder.fromMap(Map<String, dynamic> map) {
    final id = map['id'];
    final name = map['name'];
    if (id is! String || id.isEmpty || name is! String) {
      throw const FormatException('폴더 id·이름이 없음');
    }
    final ids = map['albumIds'];
    return UserFolder(
      id: id,
      name: name,
      albumIds: ids is List
          ? ids.map((e) => e.toString()).toSet().toList()
          : const [],
      createdAt:
          DateTime.tryParse(map['createdAt']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}

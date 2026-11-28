/// 백업 zip에 별도 JSON 파일로 들어가는 저장 정보 한 종류.
///
/// 앨범·아티스트 외의 새 저장 정보(폴더·묶음·공연·그룹)가 구현한다.
/// 구버전 백업에는 이 파일이 없으므로 복원 시 빈 목록으로 교체된다.
abstract interface class BackupSection {
  /// zip 안 JSON 파일 이름(예: folders.json)
  String get backupFileName;

  /// 항목 안 이미지 경로 키와 zip 안 이미지 폴더. 이미지가 없으면 둘 다 null.
  String? get backupImageKey;
  String? get backupImageFolder;

  /// 현재 저장된 항목 전체(저장 형식 그대로)
  List<Map<String, dynamic>> exportRecords();

  /// 저장된 항목을 통째로 바꾼다. 해석할 수 없어 건너뛴 항목 수를 돌려준다.
  Future<int> replaceRecords(List<Map<String, dynamic>> records);
}

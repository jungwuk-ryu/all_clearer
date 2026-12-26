const _months = {
  'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6, //
  'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
};

final _imfDate = RegExp(
    r'^\s*\w{3}, (\d{1,2}) (\w{3}) (\d{4}) (\d{2}):(\d{2}):(\d{2}) GMT\s*$');

/// `Sat, 26 Dec 2026 11:48:27 GMT` 형식(IMF-fixdate)을 읽습니다.
/// `dart:io`의 `HttpDate`는 웹에서 쓸 수 없어서 따로 둡니다.
DateTime? parseHttpDate(String? value) {
  final m = value == null ? null : _imfDate.firstMatch(value);
  final month = m == null ? null : _months[m[2]!.toLowerCase()];
  if (m == null || month == null) return null;
  return DateTime.utc(int.parse(m[3]!), month, int.parse(m[1]!),
      int.parse(m[4]!), int.parse(m[5]!), int.parse(m[6]!));
}

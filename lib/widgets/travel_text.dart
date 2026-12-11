String formatDistance(double meters) {
  if (meters < 1000) return "${(meters / 10).round() * 10} m";
  final double kilometers = meters / 1000;
  return "${kilometers < 10 ? kilometers.toStringAsFixed(1) : kilometers.round()} km";
}

String formatDuration(double seconds) {
  final int minutes = (seconds / 60).ceil();
  if (minutes < 60) return "$minutes min";
  final int hours = minutes ~/ 60;
  final int rest = minutes % 60;
  return rest == 0 ? "$hours h" : "$hours h $rest min";
}

String formatBytes(int bytes) {
  if (bytes < 1000 * 1000) return "${(bytes / 1000).ceil()} KB";
  return "${(bytes / 1000 / 1000).toStringAsFixed(1)} MB";
}

String formatCount(int value) {
  final digits = value.toString();
  final buffer = StringBuffer();
  for (var index = 0; index < digits.length; index++) {
    if (index > 0 && (digits.length - index) % 3 == 0) buffer.write(",");
    buffer.write(digits[index]);
  }
  return buffer.toString();
}

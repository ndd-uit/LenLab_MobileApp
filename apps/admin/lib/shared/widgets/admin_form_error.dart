/// Keep actionable Vietnamese validation messages, without exposing raw errors.
String adminFormError(Object error) {
  final String message;
  if (error is ArgumentError) {
    message = '${error.message}';
  } else if (error is StateError) {
    message = error.message;
  } else if (error is Exception) {
    message = error.toString().replaceFirst(RegExp(r'^Exception: '), '');
  } else {
    return 'Không thực hiện được thao tác. Vui lòng thử lại.';
  }
  final text = message.trim();
  if (text.isEmpty || text.length > 500 || !RegExp(r'[À-ỹĐđ]').hasMatch(text)) {
    return 'Không thực hiện được thao tác. Vui lòng thử lại.';
  }
  return text;
}

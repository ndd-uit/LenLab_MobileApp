import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_admin/shared/widgets/admin_form_error.dart';

void main() {
  test('Validation messages retain the field and omit technical prefixes', () {
    expect(
      adminFormError(ArgumentError('Mã voucher đã tồn tại.')),
      'Mã voucher đã tồn tại.',
    );
    expect(
      adminFormError(StateError('Voucher đã thay đổi. Hãy tải lại.')),
      'Voucher đã thay đổi. Hãy tải lại.',
    );
  });
  test('API errors retain actionable session and network messages', () {
    expect(
      adminFormError(Exception('Phiên quản trị hết hiệu lực.')),
      'Phiên quản trị hết hiệu lực.',
    );
    expect(
      adminFormError(Exception('Không kết nối được backend.')),
      'Không kết nối được backend.',
    );
  });
  test('Unexpected and technical errors have a safe Vietnamese fallback', () {
    const fallback = 'Không thực hiện được thao tác. Vui lòng thử lại.';
    expect(adminFormError(Exception('Internal Server Error')), fallback);
    expect(
      adminFormError(FormatException('Unexpected JSON at offset 3')),
      fallback,
    );
    expect(adminFormError(Object()), fallback);
  });
}

import 'package:expressdelivery/route_confirmation_sheet_fraction.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the sheet keeps its base size', () {
    final fraction = routeConfirmationSheetFraction(
      height: 914,
      classicNavigationInset: 0,
    );
    expect(fraction, closeTo(350 / 914, 0.0001));
  });

  test('the sheet never exceeds its maximum fraction', () {
    final fraction = routeConfirmationSheetFraction(
      height: 500,
      classicNavigationInset: 56,
    );
    expect(fraction, lessThanOrEqualTo(0.50));
  });

  test('the sheet never drops below its minimum fraction', () {
    final fraction = routeConfirmationSheetFraction(
      height: 2000,
      classicNavigationInset: 0,
    );
    expect(fraction, greaterThanOrEqualTo(0.34));
  });

  test('a zero-height screen falls back to a safe default', () {
    final fraction = routeConfirmationSheetFraction(
      height: 0,
      classicNavigationInset: 0,
    );
    expect(fraction, .42);
  });
}

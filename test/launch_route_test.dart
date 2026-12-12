import 'package:altra/data/services/launch_route.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only known pages can be opened from Android', () {
    expect(LaunchRoute.clean('/quick'), '/quick');
    expect(LaunchRoute.clean('/tx/new'), '/tx/new');
    expect(LaunchRoute.clean('/settings'), isNull);
    expect(LaunchRoute.clean('/tx/5/edit'), isNull);
    expect(LaunchRoute.clean(''), isNull);
    expect(LaunchRoute.clean(null), isNull);
    expect(LaunchRoute.clean(42), isNull);
  });
}

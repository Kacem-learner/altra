import 'package:altra/data/services/notification_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

void main() {
  setUpAll(tzdata.initializeTimeZones);

  test('device location is a real IANA zone with the device offset', () {
    final now = DateTime.now();
    final loc = NotificationService.deviceLocation(now);
    expect(tz.timeZoneDatabase.locations.containsKey(loc.name), isTrue);
    final zone = loc.timeZone(now.toUtc().millisecondsSinceEpoch);
    expect(zone.offset, now.timeZoneOffset);
  });
}

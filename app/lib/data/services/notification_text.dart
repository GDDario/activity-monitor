import 'dart:ui' show PlatformDispatcher;

/// Dates and times in notifications, written like the ones in the app, which
/// has no widget localizations to offer to a background notification.
String notificationTime(DateTime at, {required bool pt}) {
  final minute = at.minute.toString().padLeft(2, '0');
  // Portuguese always uses 24 hours; English follows the device.
  if (pt || PlatformDispatcher.instance.alwaysUse24HourFormat) {
    return '${at.hour.toString().padLeft(2, '0')}:$minute';
  }
  final hour = at.hour % 12 == 0 ? 12 : at.hour % 12;
  return '$hour:$minute ${at.hour < 12 ? 'AM' : 'PM'}';
}

String notificationDate(DateTime at, {required bool pt}) => pt
    ? '${at.day.toString().padLeft(2, '0')}/${at.month.toString().padLeft(2, '0')}/${at.year}'
    : '${_months[at.month - 1]} ${at.day}, ${at.year}';

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

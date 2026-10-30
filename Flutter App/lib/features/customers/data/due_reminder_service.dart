import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/utils/formatters.dart';
import '../domain/customer.dart';

/// Opens the SMS app with a pre-filled due reminder. The shopkeeper reviews
/// and sends it themselves — nothing is sent automatically, and no SMS
/// gateway or extra permission is needed.
class DueReminderService {
  const DueReminderService();

  /// Pure, so the message and URI are unit-testable.
  static Uri buildUri(Customer customer) => Uri(
        scheme: 'sms',
        path: customer.phone,
        // Encoded by hand: `queryParameters` encodes spaces as '+', which
        // several Android SMS apps display literally.
        query: 'body=${Uri.encodeComponent(reminderText(customer))}',
      );

  static String reminderText(Customer customer) =>
      'Hi ${customer.fullName}, a gentle reminder that '
      '${formatRupees(customer.due)} is due on your Billora khata. Thank you!';

  Future<void> send(Customer customer) async {
    if (customer.phone.isEmpty) {
      throw const ValidationException('This customer has no phone number.');
    }
    // `launchUrl` (not `canLaunchUrl`) — the latter needs a <queries>
    // manifest entry on Android 11+ and returned false on the old code path.
    final launched = await launchUrl(buildUri(customer));
    if (!launched) {
      throw const ValidationException(
          'No SMS app is available on this device.');
    }
  }
}

final dueReminderServiceProvider =
    Provider<DueReminderService>((ref) => const DueReminderService());

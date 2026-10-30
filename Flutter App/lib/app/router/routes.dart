/// Every path in the app, in one place, so a typo is a compile error
/// instead of a "page not found" at runtime.
abstract final class Routes {
  // Tabs (inside the shell).
  static const dashboard = '/dashboard';
  static const khata = '/khata';
  static const inventory = '/inventory';

  // Full-screen flows (root navigator, no nav bar).
  static const newItem = '/inventory/new';
  static String editItem(String id) => '/inventory/item/$id';
  static const scan = '/scan';
  static const checkout = '/checkout';
  static const checkoutCustomer = '/checkout/customer';
  static const bill = '/dashboard/bill';
}

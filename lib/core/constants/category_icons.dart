import 'package:material_ui/material_ui.dart';

/// Icon set for categories. Keys are stored in the database.
const Map<String, IconData> categoryIcons = {
  'food': Icons.restaurant_rounded,
  'transportation': Icons.directions_bus_rounded,
  'education': Icons.menu_book_rounded,
  'bills': Icons.receipt_long_rounded,
  'shopping': Icons.shopping_bag_rounded,
  'entertainment': Icons.movie_rounded,
  'health': Icons.favorite_rounded,
  'personal': Icons.face_rounded,
  'school_supplies': Icons.edit_rounded,
  'printing': Icons.print_rounded,
  'projects': Icons.assignment_rounded,
  'school_fees': Icons.account_balance_rounded,
  'salary': Icons.work_rounded,
  'allowance': Icons.account_balance_wallet_rounded,
  'part_time': Icons.schedule_rounded,
  'business': Icons.storefront_rounded,
  'gifts': Icons.card_giftcard_rounded,
  'coffee': Icons.local_cafe_rounded,
  'home': Icons.home_rounded,
  'phone': Icons.smartphone_rounded,
  'internet': Icons.wifi_rounded,
  'savings': Icons.savings_rounded,
  'pets': Icons.pets_rounded,
  'sports': Icons.sports_basketball_rounded,
  'travel': Icons.flight_rounded,
  'beauty': Icons.spa_rounded,
  'games': Icons.sports_esports_rounded,
  'family': Icons.family_restroom_rounded,
  'other': Icons.more_horiz_rounded,
};

IconData iconForKey(String key) => categoryIcons[key] ?? Icons.more_horiz_rounded;

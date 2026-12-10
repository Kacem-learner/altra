class CurrencyOption {
  const CurrencyOption(this.code, this.symbol, this.name);
  final String code;
  final String symbol;
  final String name;
}

/// Display currencies (all use 2 decimal places). Changing the currency only
/// changes how amounts are displayed; no conversion is performed.
const currencies = <CurrencyOption>[
  CurrencyOption('PHP', '₱', 'Philippine Peso'),
  CurrencyOption('USD', '\$', 'US Dollar'),
  CurrencyOption('EUR', '€', 'Euro'),
  CurrencyOption('GBP', '£', 'British Pound'),
  CurrencyOption('SGD', 'S\$', 'Singapore Dollar'),
  CurrencyOption('AUD', 'A\$', 'Australian Dollar'),
  CurrencyOption('CAD', 'C\$', 'Canadian Dollar'),
  CurrencyOption('HKD', 'HK\$', 'Hong Kong Dollar'),
  CurrencyOption('MYR', 'RM', 'Malaysian Ringgit'),
  CurrencyOption('INR', '₹', 'Indian Rupee'),
  CurrencyOption('AED', 'AED ', 'UAE Dirham'),
  CurrencyOption('SAR', 'SAR ', 'Saudi Riyal'),
];

CurrencyOption currencyFor(String code) =>
    currencies.firstWhere((c) => c.code == code, orElse: () => currencies.first);

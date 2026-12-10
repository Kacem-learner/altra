class DefaultCategory {
  const DefaultCategory(this.name, this.type, this.iconKey,
      {this.studentOnly = false, required this.sortOrder});
  final String name;
  final String type;
  final String iconKey;
  final bool studentOnly;
  final int sortOrder;
}

const defaultCategories = <DefaultCategory>[
  // Expenses
  DefaultCategory('Food', 'expense', 'food', sortOrder: 1),
  DefaultCategory('Transportation', 'expense', 'transportation', sortOrder: 2),
  DefaultCategory('Education', 'expense', 'education', sortOrder: 3),
  DefaultCategory('Bills', 'expense', 'bills', sortOrder: 4),
  DefaultCategory('Shopping', 'expense', 'shopping', sortOrder: 5),
  DefaultCategory('Entertainment', 'expense', 'entertainment', sortOrder: 6),
  DefaultCategory('Health', 'expense', 'health', sortOrder: 7),
  DefaultCategory('Personal', 'expense', 'personal', sortOrder: 8),
  DefaultCategory('School supplies', 'expense', 'school_supplies',
      studentOnly: true, sortOrder: 9),
  DefaultCategory('Printing and photocopying', 'expense', 'printing',
      studentOnly: true, sortOrder: 10),
  DefaultCategory('Projects and assignments', 'expense', 'projects',
      studentOnly: true, sortOrder: 11),
  DefaultCategory('School fees', 'expense', 'school_fees',
      studentOnly: true, sortOrder: 12),
  DefaultCategory('Other', 'expense', 'other', sortOrder: 99),
  // Income
  DefaultCategory('Salary', 'income', 'salary', sortOrder: 1),
  DefaultCategory('Allowance', 'income', 'allowance', sortOrder: 2),
  DefaultCategory('Part-time work', 'income', 'part_time', sortOrder: 3),
  DefaultCategory('Business', 'income', 'business', sortOrder: 4),
  DefaultCategory('Gifts', 'income', 'gifts', sortOrder: 5),
  DefaultCategory('Other', 'income', 'other', sortOrder: 99),
];

/// Name of the default income category used for allowance entries.
const allowanceCategoryName = 'Allowance';

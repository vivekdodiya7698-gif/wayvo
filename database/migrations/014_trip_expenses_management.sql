-- Migration 014: WAYVO Trip Expenses Management & Admin-Managed Expense Categories

CREATE TABLE IF NOT EXISTS expense_categories (
  id SMALLINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  category_key VARCHAR(64) NOT NULL UNIQUE,
  label VARCHAR(80) NOT NULL,
  summary_group ENUM('fuel', 'food', 'hotel', 'toll_parking', 'other') NOT NULL DEFAULT 'other',
  icon_key VARCHAR(40) NOT NULL DEFAULT 'receipt',
  color_hex VARCHAR(16) NOT NULL DEFAULT '#64748B',
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  sort_order SMALLINT UNSIGNED NOT NULL DEFAULT 100,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB;

INSERT INTO expense_categories (category_key, label, summary_group, icon_key, color_hex, is_active, sort_order)
VALUES
  ('petrol', 'Petrol', 'fuel', 'local_gas_station', '#E65100', 1, 1),
  ('diesel', 'Diesel', 'fuel', 'local_gas_station', '#D84315', 1, 2),
  ('cng', 'CNG', 'fuel', 'propane_tank', '#2E7D32', 1, 3),
  ('ev_charging', 'EV Charging', 'fuel', 'ev_station', '#0288D1', 1, 4),
  ('food_drinks', 'Food & Drinks', 'food', 'restaurant', '#F57C00', 1, 5),
  ('hotel', 'Hotel / Accommodation', 'hotel', 'hotel', '#7B1FA2', 1, 6),
  ('toll', 'Toll Charges', 'toll_parking', 'toll', '#1565C0', 1, 7),
  ('parking', 'Parking', 'toll_parking', 'local_parking', '#00838F', 1, 8),
  ('vehicle_maintenance', 'Vehicle Maintenance', 'other', 'build_circle', '#455A64', 1, 9),
  ('shopping', 'Shopping', 'other', 'shopping_bag', '#C2185B', 1, 10),
  ('tickets', 'Tickets / Entry Fees', 'other', 'confirmation_number', '#5E35B1', 1, 11),
  ('other', 'Other Expenses', 'other', 'receipt_long', '#546E7A', 1, 12)
ON DUPLICATE KEY UPDATE
  label = VALUES(label),
  summary_group = VALUES(summary_group),
  icon_key = VALUES(icon_key),
  color_hex = VALUES(color_hex),
  sort_order = VALUES(sort_order);

-- Expand trip_expenses category from fixed ENUM to VARCHAR(64) so all 12 + admin categories work cleanly
ALTER TABLE trip_expenses
  MODIFY COLUMN category VARCHAR(64) NOT NULL;

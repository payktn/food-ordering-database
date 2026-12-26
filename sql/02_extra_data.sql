-- =====================================================================
-- File   : 02_extra_data.sql
-- Purpose: Data Manipulation Language (INSERT / UPDATE / DELETE) for the
--          data that does NOT come from Kaggle:
--            * extra real-world rows for the small Kaggle lookup tables
--              (so every master table has at least 10 rows)
--            * promotion_coupons (master, created entity)
--            * payments, reviews, dine_in_orders, delivery_orders
--              (transaction tables, created entities)
--          Every row points at REAL Kaggle orders / members / restaurants.
-- Run    : AFTER the DDL script and AFTER etl_load.py has loaded the
--          Kaggle CSV files (etl_load.py runs this file automatically).
-- Data   : the Kaggle data is from Israel (Tel Aviv area), Jan-Jul 2020,
--          prices in ILS, so the new data follows the same setting.
-- =====================================================================
USE food_ordering;

-- ---------------------------------------------------------------------
-- 1) INSERT - extra master rows (Kaggle lookups had only 3-5 rows)
-- ---------------------------------------------------------------------
-- More cities of the Tel Aviv (Gush Dan) metropolitan area
INSERT INTO cities (city_id, city_name) VALUES
  (6, 'Holon'), (7, 'Bat Yam'), (8, 'Petah Tikva'), (9, 'Ra''anana'), (10, 'Netanya');

INSERT INTO restaurant_types (restaurant_type_id, restaurant_type) VALUES
  (6, 'Mexican'), (7, 'Japanese'), (8, 'Mediterranean'), (9, 'Thai'), (10, 'Middle Eastern');

INSERT INTO meal_types (meal_type_id, meal_type) VALUES
  (5, 'Fish'), (6, 'Lamb'), (7, 'Seafood'), (8, 'Vegetarian'), (9, 'Turkey'), (10, 'Egg');

INSERT INTO serve_types (serve_type_id, serve_type) VALUES
  (4, 'Side'), (5, 'Soup'), (6, 'Salad'), (7, 'Drink'), (8, 'Snack'), (9, 'Breakfast'), (10, 'Kids Menu');

-- ---------------------------------------------------------------------
-- 2) INSERT - promotion coupons (12 campaigns in 2020; several follow
--    Israeli holidays: Tu BiShvat, Purim, Passover, Shavuot)
-- ---------------------------------------------------------------------
INSERT INTO promotion_coupons
  (coupon_id, coupon_code, discount_percentage, minimum_amount, valid_from, valid_until, is_active) VALUES
  (1, 'WELCOME10', 0.100, 50.00, '2020-01-01', '2020-12-31', 1),
  (2, 'LUNCH15', 0.150, 80.00, '2020-01-01', '2020-06-30', 1),
  (3, 'FAMILY20', 0.200, 150.00, '2020-02-01', '2020-05-31', 1),
  (4, 'WEEKEND5', 0.050, 0.00, '2020-01-01', '2020-12-31', 1),
  (5, 'SPRING12', 0.120, 60.00, '2020-03-01', '2020-04-30', 1),
  (6, 'TUBISHVAT8', 0.080, 30.00, '2020-02-08', '2020-02-12', 1),
  (7, 'PURIM15', 0.150, 70.00, '2020-03-08', '2020-03-12', 1),
  (8, 'PASSOVER18', 0.180, 100.00, '2020-04-08', '2020-04-16', 1),
  (9, 'STAYHOME20', 0.200, 90.00, '2020-03-20', '2020-05-03', 1),
  (10, 'SHAVUOT10', 0.100, 50.00, '2020-05-27', '2020-05-31', 1),
  (11, 'SUMMER10', 0.100, 60.00, '2020-06-15', '2020-08-31', 1),
  (12, 'NEWMEMBER25', 0.250, 120.00, '2020-01-01', '2020-03-31', 1);

-- ---------------------------------------------------------------------
-- 3) UPDATE - record which Kaggle orders used a coupon.
--    Each order was checked: order date inside the coupon period,
--    order total >= minimum_amount, and the member uses that coupon once.
-- ---------------------------------------------------------------------
-- WELCOME10
UPDATE orders SET coupon_id = 1 WHERE order_id IN (20716, 22201);
-- LUNCH15
UPDATE orders SET coupon_id = 2 WHERE order_id IN (7309, 33560);
-- FAMILY20
UPDATE orders SET coupon_id = 3 WHERE order_id IN (21491, 24483);
-- WEEKEND5
UPDATE orders SET coupon_id = 4 WHERE order_id IN (13275, 22863);
-- SPRING12
UPDATE orders SET coupon_id = 5 WHERE order_id IN (22830);
-- TUBISHVAT8
UPDATE orders SET coupon_id = 6 WHERE order_id IN (7940);
-- PURIM15
UPDATE orders SET coupon_id = 7 WHERE order_id IN (14385);
-- STAYHOME20
UPDATE orders SET coupon_id = 9 WHERE order_id IN (18070, 21871);
-- SHAVUOT10
UPDATE orders SET coupon_id = 10 WHERE order_id IN (29839);
-- SUMMER10
UPDATE orders SET coupon_id = 11 WHERE order_id IN (35504);
-- NEWMEMBER25
UPDATE orders SET coupon_id = 12 WHERE order_id IN (6282);

-- ---------------------------------------------------------------------
-- 4) UPDATE - set the discriminator (service_type) on the orders that we
--    specialise. This must happen BEFORE inserting the subtype rows,
--    because the subtypes reference orders(order_id, service_type).
-- ---------------------------------------------------------------------
UPDATE orders SET service_type = 'Dine-in'
 WHERE order_id IN (2660, 3444, 7309, 8023, 8598, 8862, 10611, 13046, 13230, 13834, 14385, 14905, 15539, 15763, 17052, 17806, 17889, 18218, 18753, 19190, 21491, 21871, 22201, 22635, 22830, 22863, 24083, 26329, 27332, 28950, 29476, 29624, 30205, 32772, 33078, 33383, 35078, 35340, 35504, 35558);

UPDATE orders SET service_type = 'Delivery'
 WHERE order_id IN (3103, 4112, 4270, 4983, 5128, 6282, 6549, 7388, 7567, 7692, 7940, 10687, 11537, 12543, 12772, 13275, 14226, 15038, 15802, 18070, 19543, 20143, 20716, 23404, 24259, 24483, 24820, 26103, 27276, 28520, 29101, 29567, 29839, 31038, 31327, 31494, 31644, 33560, 34873, 35905);

-- ---------------------------------------------------------------------
-- 5) INSERT - dine_in_orders (subtype of orders, 40 rows)
--    seated_at is a few minutes before the order was keyed in;
--    closed_at is when the bill was closed.
-- ---------------------------------------------------------------------
INSERT INTO dine_in_orders (order_id, guest_count, table_number, seated_at, closed_at) VALUES
  (2660, 2, 1, '2020-01-14 19:43:00', '2020-01-14 21:24:00'),
  (3444, 2, 24, '2020-01-18 19:47:00', '2020-01-18 21:00:00'),
  (7309, 4, 1, '2020-02-07 13:24:00', '2020-02-07 14:59:00'),
  (8023, 1, 3, '2020-02-11 11:31:00', '2020-02-11 13:01:00'),
  (8598, 1, 9, '2020-02-13 23:10:00', '2020-02-14 00:03:00'),
  (8862, 4, 13, '2020-02-15 14:16:00', '2020-02-15 15:46:00'),
  (10611, 3, 15, '2020-02-24 19:20:00', '2020-02-24 20:26:00'),
  (13046, 1, 20, '2020-03-05 20:09:00', '2020-03-05 21:04:00'),
  (13230, 1, 8, '2020-03-06 19:39:00', '2020-03-06 20:48:00'),
  (13834, 2, 5, '2020-03-09 21:42:00', '2020-03-09 22:44:00'),
  (14385, 3, 8, '2020-03-12 21:45:00', '2020-03-12 22:39:00'),
  (14905, 1, 24, '2020-03-15 19:19:00', '2020-03-15 20:35:00'),
  (15539, 3, 16, '2020-03-18 20:04:00', '2020-03-18 21:49:00'),
  (15763, 2, 9, '2020-03-19 21:36:00', '2020-03-19 22:35:00'),
  (17052, 3, 9, '2020-03-26 18:56:00', '2020-03-26 19:51:00'),
  (17806, 2, 8, '2020-03-30 14:43:00', '2020-03-30 16:07:00'),
  (17889, 2, 4, '2020-03-30 21:16:00', '2020-03-30 22:48:00'),
  (18218, 4, 22, '2020-04-01 19:19:00', '2020-04-01 20:18:00'),
  (18753, 2, 4, '2020-04-04 15:34:00', '2020-04-04 17:08:00'),
  (19190, 4, 10, '2020-04-06 20:44:00', '2020-04-06 21:47:00'),
  (21491, 4, 1, '2020-04-18 18:50:00', '2020-04-18 20:05:00'),
  (21871, 5, 8, '2020-04-20 18:14:00', '2020-04-20 19:29:00'),
  (22201, 4, 14, '2020-04-22 13:05:00', '2020-04-22 13:56:00'),
  (22635, 1, 16, '2020-04-24 19:47:00', '2020-04-24 20:42:00'),
  (22830, 1, 1, '2020-04-25 19:05:00', '2020-04-25 20:30:00'),
  (22863, 1, 9, '2020-04-25 20:12:00', '2020-04-25 20:57:00'),
  (24083, 2, 20, '2020-05-01 19:21:00', '2020-05-01 20:43:00'),
  (26329, 2, 23, '2020-05-13 13:54:00', '2020-05-13 14:41:00'),
  (27332, 3, 4, '2020-05-18 19:53:00', '2020-05-18 21:26:00'),
  (28950, 1, 23, '2020-05-26 21:33:00', '2020-05-26 22:57:00'),
  (29476, 1, 12, '2020-05-29 19:40:00', '2020-05-29 21:06:00'),
  (29624, 4, 13, '2020-05-30 16:53:00', '2020-05-30 18:05:00'),
  (30205, 2, 10, '2020-06-02 13:07:00', '2020-06-02 13:48:00'),
  (32772, 1, 19, '2020-06-15 11:12:00', '2020-06-15 12:41:00'),
  (33078, 2, 16, '2020-06-16 19:24:00', '2020-06-16 21:06:00'),
  (33383, 1, 21, '2020-06-18 12:14:00', '2020-06-18 13:42:00'),
  (35078, 1, 5, '2020-06-26 21:38:00', '2020-06-26 22:38:00'),
  (35340, 2, 19, '2020-06-28 13:21:00', '2020-06-28 14:48:00'),
  (35504, 2, 14, '2020-06-29 12:44:00', '2020-06-29 13:43:00'),
  (35558, 2, 2, '2020-06-29 18:56:00', '2020-06-29 20:23:00');

-- ---------------------------------------------------------------------
-- 6) INSERT - delivery_orders (subtype of orders, 40 rows)
--    street_address is in the member's own city (city_id); phone numbers use the Israeli
--    mobile format 05x-xxx-xxxx.
-- ---------------------------------------------------------------------
INSERT INTO delivery_orders
  (order_id, recipient_name, recipient_phone, street_address, city_id, delivery_status,
   dispatched_at, delivered_at, delivery_instructions) VALUES
  (3103, 'Blake Dyer', '053-124-9656', '34 Bialik St', 3, 'Delivered', '2020-01-16 22:16:00', '2020-01-16 22:35:00', NULL),
  (4112, 'Hanna Shelton', '054-791-7308', '158 Borochov St', 5, 'Delivered', '2020-01-21 22:10:00', '2020-01-21 22:42:00', 'Call when you arrive'),
  (4270, 'Patryk Burgess', '052-227-3599', '122 Sokolov St', 4, 'Delivered', '2020-01-22 20:17:00', '2020-01-22 20:41:00', 'Do not ring the bell, baby sleeping'),
  (4983, 'Subhaan Washington', '054-472-9797', '109 Sirkin St', 5, 'Cancelled', NULL, NULL, NULL),
  (5128, 'Keir Broughton', '052-301-5661', '167 Ha-Shalom St', 5, 'Cancelled', NULL, NULL, NULL),
  (6282, 'Maison Watt', '050-729-5215', '170 Bialik St', 2, 'Delivered', '2020-02-02 11:41:00', '2020-02-02 11:56:00', 'Please bring extra napkins'),
  (6549, 'Sonia Rosales', '050-206-6620', '46 Ha-Shalom St', 5, 'Delivered', '2020-02-03 15:47:00', '2020-02-03 16:18:00', 'Office reception, ask for the marketing team'),
  (7388, 'Sydney Wells', '053-395-9312', '61 Frishman St', 1, 'Delivered', '2020-02-07 21:03:00', '2020-02-07 21:28:00', NULL),
  (7567, 'Michal Avraham', '058-151-2997', '144 Ussishkin St', 3, 'Out for Delivery', '2020-02-08 20:27:00', NULL, 'Entrance from the back yard'),
  (7692, 'Lior Azoulay', '052-976-8420', '37 Rothschild Blvd', 1, 'Delivered', '2020-02-09 14:04:00', '2020-02-09 14:30:00', 'Building code 9985, 4th floor'),
  (7940, 'Whitney Farrington', '054-576-2628', '41 Ussishkin St', 3, 'Delivered', '2020-02-10 20:22:00', '2020-02-10 20:41:00', NULL),
  (10687, 'Shannon Harwood', '054-712-2871', '122 Sirkin St', 5, 'Delivered', '2020-02-24 22:50:00', '2020-02-24 23:21:00', NULL),
  (11537, 'Asia Tang', '053-125-2116', '154 Sokolov St', 4, 'Delivered', '2020-02-28 20:53:00', '2020-02-28 21:04:00', 'Knock twice'),
  (12543, 'Ari Barr', '053-101-6964', '48 Ha-Shoftim St', 3, 'Delivered', '2020-03-03 12:08:00', '2020-03-03 12:30:00', 'Second entrance, next to the pharmacy'),
  (12772, 'Simeon Guevara', '052-716-9613', '54 Ahuza St', 3, 'Delivered', '2020-03-04 13:54:00', '2020-03-04 14:29:00', NULL),
  (13275, 'Simone Morse', '058-635-6107', '5 Katznelson St', 5, 'Delivered', '2020-03-06 21:47:00', '2020-03-06 22:03:00', 'Call when you arrive'),
  (14226, 'Alyx Conway', '058-771-1274', '143 Frishman St', 1, 'Delivered', '2020-03-12 11:56:00', '2020-03-12 12:12:00', NULL),
  (15038, 'Alexa Stokes', '053-967-6125', '30 Rothschild Blvd', 1, 'Delivered', '2020-03-16 12:51:00', '2020-03-16 13:01:00', 'Call when you arrive'),
  (15802, 'Jiya Raymond', '050-971-8890', '158 Sirkin St', 5, 'Delivered', '2020-03-20 12:33:00', '2020-03-20 12:54:00', NULL),
  (18070, 'Omer Shapiro', '052-200-3685', '44 Sokolov St', 4, 'Delivered', '2020-03-31 21:41:00', '2020-03-31 22:09:00', 'Building code 2131, 4th floor'),
  (19543, 'Ellena Castro', '058-709-3112', '122 Ha-Nassi St', 4, 'Delivered', '2020-04-08 20:08:00', '2020-04-08 20:22:00', 'Gate code 4660'),
  (20143, 'Bilaal Berry', '053-601-3010', '175 Jabotinsky Rd', 2, 'Delivered', '2020-04-11 18:07:00', '2020-04-11 18:30:00', 'Please bring extra napkins'),
  (20716, 'Anton Ray', '058-290-9905', '6 Sirkin St', 5, 'Delivered', '2020-04-14 14:13:00', '2020-04-14 14:36:00', NULL),
  (23404, 'Bridie Morales', '052-714-8664', '176 Krinitzi St', 2, 'Delivered', '2020-04-28 16:59:00', '2020-04-28 17:18:00', 'Knock twice'),
  (24259, 'Yu Hudson', '050-842-3189', '68 Allenby St', 1, 'Delivered', '2020-05-02 12:30:00', '2020-05-02 13:02:00', 'Office reception, ask for the marketing team'),
  (24483, 'Seth Calvert', '053-594-2505', '107 Ha-Shoftim St', 3, 'Delivered', '2020-05-03 14:11:00', '2020-05-03 14:21:00', NULL),
  (24820, 'Osian England', '052-714-3076', '170 Ben Gurion St', 4, 'Delivered', '2020-05-05 13:27:00', '2020-05-05 13:48:00', 'Gate code 3385'),
  (26103, 'Brandi Travis', '053-968-8599', '18 King George St', 1, 'Delivered', '2020-05-12 13:29:00', '2020-05-12 13:51:00', NULL),
  (27276, 'Leoni Lindsay', '052-737-9312', '37 Bialik St', 2, 'Delivered', '2020-05-18 13:42:00', '2020-05-18 13:55:00', NULL),
  (28520, 'Shira Ben-David', '050-804-8647', '119 Ben Yehuda St', 1, 'Delivered', '2020-05-24 20:18:00', '2020-05-24 20:42:00', 'Please call, the intercom is broken'),
  (29101, 'Christos Rodriquez', '053-254-3469', '157 Bialik St', 3, 'Delivered', '2020-05-27 20:09:00', '2020-05-27 20:21:00', NULL),
  (29567, 'Samuel Huerta', '053-977-8439', '64 Herzl St', 2, 'Delivered', '2020-05-30 11:52:00', '2020-05-30 12:23:00', 'Entrance from the back yard'),
  (29839, 'Willie Cairns', '058-215-7326', '130 Ben Gurion St', 4, 'Delivered', '2020-05-31 17:28:00', '2020-05-31 17:42:00', NULL),
  (31038, 'Shanay Reyna', '058-338-8696', '153 Weizmann St', 5, 'Delivered', '2020-06-06 19:38:00', '2020-06-06 20:07:00', 'Call when you arrive'),
  (31327, 'Sadie Waller', '058-739-8877', '12 Jabotinsky Rd', 2, 'Delivered', '2020-06-08 12:01:00', '2020-06-08 12:28:00', 'Building code 1509, 2nd floor'),
  (31494, 'Noa Levi', '052-228-6407', '16 Ha-Roeh St', 2, 'Delivered', '2020-06-08 22:17:00', '2020-06-08 22:46:00', NULL),
  (31644, 'Griff Blackwell', '053-935-5091', '79 Sokolov St', 3, 'Delivered', '2020-06-09 20:15:00', '2020-06-09 20:36:00', 'Building code 1608, 3rd floor'),
  (33560, 'Macie Lara', '058-382-3954', '95 Ahuza St', 3, 'Delivered', '2020-06-19 12:54:00', '2020-06-19 13:14:00', 'Please bring extra napkins'),
  (34873, 'Simon Mccormick', '052-496-5346', '152 Hanadiv St', 4, 'Delivered', '2020-06-25 21:51:00', '2020-06-25 22:10:00', 'No cutlery needed, thank you'),
  (35905, 'Sydney Wells', '053-132-3468', '178 Ibn Gabirol St', 1, 'Delivered', '2020-07-01 16:20:00', '2020-07-01 16:37:00', 'Entrance from the back yard');

-- ---------------------------------------------------------------------
-- 7) INSERT - payments (48 rows, one per paid order)
--    amount = total_order, minus the coupon discount when a coupon was used.
--    Cash payments have no transaction reference.
-- ---------------------------------------------------------------------
INSERT INTO payments (order_id, paid_at, amount, payment_method, transaction_reference) VALUES
  (2660, '2020-01-14 21:24:00', 191.96, 'Mobile Wallet', 'TXN20200114-02660'),
  (3103, '2020-01-16 21:48:00', 129.57, 'Mobile Wallet', 'TXN20200116-03103'),
  (4554, '2020-01-24 11:40:00', 71.27, 'Credit Card', 'TXN20200124-04554'),
  (6282, '2020-02-02 11:14:00', 193.07, 'Credit Card', 'TXN20200202-06282'),
  (6549, '2020-02-03 15:32:00', 111.92, 'Credit Card', 'TXN20200203-06549'),
  (7309, '2020-02-07 14:59:00', 189.84, 'Mobile Wallet', 'TXN20200207-07309'),
  (7388, '2020-02-07 20:40:00', 94.37, 'Credit Card', 'TXN20200207-07388'),
  (7567, '2020-02-08 20:45:00', 162.96, 'Cash', NULL),
  (7662, '2020-02-09 12:55:00', 30.79, 'Credit Card', 'TXN20200209-07662'),
  (7692, '2020-02-09 13:46:00', 104.26, 'Credit Card', 'TXN20200209-07692'),
  (7940, '2020-02-10 20:07:00', 176.46, 'Mobile Wallet', 'TXN20200210-07940'),
  (8862, '2020-02-15 15:46:00', 177.63, 'Debit Card', 'TXN20200215-08862'),
  (10982, '2020-02-26 13:39:00', 153.15, 'Mobile Wallet', 'TXN20200226-10982'),
  (11537, '2020-02-28 20:40:00', 64.36, 'Credit Card', 'TXN20200228-11537'),
  (12543, '2020-03-03 11:39:00', 151.76, 'Mobile Wallet', 'TXN20200303-12543'),
  (13275, '2020-03-06 21:20:00', 159.44, 'Credit Card', 'TXN20200306-13275'),
  (14385, '2020-03-12 22:39:00', 132.64, 'Cash', NULL),
  (14679, '2020-03-14 15:35:00', 145.49, 'Mobile Wallet', 'TXN20200314-14679'),
  (15539, '2020-03-18 21:49:00', 229.50, 'Credit Card', 'TXN20200318-15539'),
  (15763, '2020-03-19 22:35:00', 100.12, 'Credit Card', 'TXN20200319-15763'),
  (17806, '2020-03-30 16:07:00', 175.46, 'Credit Card', 'TXN20200330-17806'),
  (17889, '2020-03-30 22:48:00', 219.82, 'Debit Card', 'TXN20200330-17889'),
  (18070, '2020-03-31 21:23:00', 81.68, 'Debit Card', 'TXN20200331-18070'),
  (19190, '2020-04-06 21:47:00', 244.13, 'Cash', NULL),
  (19543, '2020-04-08 19:51:00', 97.75, 'Mobile Wallet', 'TXN20200408-19543'),
  (20716, '2020-04-14 13:53:00', 95.86, 'Mobile Wallet', 'TXN20200414-20716'),
  (21491, '2020-04-18 20:05:00', 150.46, 'Mobile Wallet', 'TXN20200418-21491'),
  (21871, '2020-04-20 19:29:00', 223.11, 'Credit Card', 'TXN20200420-21871'),
  (22201, '2020-04-22 13:56:00', 176.41, 'Debit Card', 'TXN20200422-22201'),
  (22635, '2020-04-24 20:42:00', 32.08, 'Credit Card', 'TXN20200424-22635'),
  (22830, '2020-04-25 20:30:00', 63.76, 'Mobile Wallet', 'TXN20200425-22830'),
  (22863, '2020-04-25 20:57:00', 88.07, 'Credit Card', 'TXN20200425-22863'),
  (23335, '2020-04-28 12:35:00', 34.29, 'Mobile Wallet', 'TXN20200428-23335'),
  (23919, '2020-05-01 12:06:00', 67.95, 'Debit Card', 'TXN20200501-23919'),
  (24483, '2020-05-03 13:52:00', 139.96, 'Mobile Wallet', 'TXN20200503-24483'),
  (27276, '2020-05-18 13:55:00', 59.53, 'Cash', NULL),
  (27332, '2020-05-18 21:26:00', 145.87, 'Credit Card', 'TXN20200518-27332'),
  (28520, '2020-05-24 20:00:00', 31.18, 'Mobile Wallet', 'TXN20200524-28520'),
  (28950, '2020-05-26 22:57:00', 99.78, 'Cash', NULL),
  (29567, '2020-05-30 11:36:00', 112.22, 'Debit Card', 'TXN20200530-29567'),
  (29839, '2020-05-31 17:02:00', 126.74, 'Mobile Wallet', 'TXN20200531-29839'),
  (30205, '2020-06-02 13:48:00', 134.60, 'Debit Card', 'TXN20200602-30205'),
  (31327, '2020-06-08 12:28:00', 104.12, 'Cash', NULL),
  (32772, '2020-06-15 12:41:00', 52.75, 'Credit Card', 'TXN20200615-32772'),
  (33560, '2020-06-19 12:29:00', 123.96, 'Debit Card', 'TXN20200619-33560'),
  (34873, '2020-06-25 22:10:00', 97.77, 'Cash', NULL),
  (35340, '2020-06-28 14:48:00', 136.55, 'Credit Card', 'TXN20200628-35340'),
  (35504, '2020-06-29 13:43:00', 101.92, 'Credit Card', 'TXN20200629-35504');

-- ---------------------------------------------------------------------
-- 8) INSERT - reviews (42 rows). Every reviewer has a completed order
--    at the reviewed restaurant (checked by trigger trg_review_has_order).
--    The last row is an accidental double submission, removed in step 10.
-- ---------------------------------------------------------------------
INSERT INTO reviews (member_id, restaurant_id, rating, review_text, created_at) VALUES
  (43, 25, 4, 'Good meal overall, would come back.', '2020-07-02 16:03:00'),
  (190, 8, 2, 'They forgot the drinks and did not answer the phone.', '2020-01-08 19:21:00'),
  (43, 12, 3, 'The restaurant was too noisy on a Thursday night.', '2020-04-05 13:51:00'),
  (121, 11, 5, 'Excellent food, everything arrived hot and fresh.', '2020-06-15 17:16:00'),
  (198, 24, 3, 'Okay for a quick lunch, a bit overpriced.', '2020-04-05 14:25:00'),
  (119, 16, 1, 'Food arrived cold and the box was broken.', '2020-01-12 09:54:00'),
  (59, 17, 3, 'Food was fine but arrived lukewarm.', '2020-07-01 20:23:00'),
  (120, 21, 4, 'Food was good, packaging could be better.', '2020-05-27 18:15:00'),
  (36, 17, 2, 'Portion was small for the price.', '2020-04-04 13:08:00'),
  (169, 15, 4, 'Very good food, delivery was a little slow.', '2020-05-31 14:00:00'),
  (29, 8, 4, 'Main course was great, dessert was only okay.', '2020-06-18 09:08:00'),
  (6, 16, 4, 'Solid lunch option near the office.', '2020-03-03 11:27:00'),
  (196, 25, 4, 'Tasty and good value for the price.', '2020-01-14 08:34:00'),
  (68, 21, 1, 'Wrong meal delivered and nobody answered the phone.', '2020-02-12 21:05:00'),
  (141, 14, 5, 'The chicken was perfectly cooked, highly recommended.', '2020-01-29 13:21:00'),
  (193, 11, 4, 'Arrived on time, one side dish was missing but they refunded it.', '2020-03-18 15:47:00'),
  (60, 5, 4, 'Nice atmosphere, the starter could be bigger.', '2020-04-12 15:49:00'),
  (143, 27, 4, 'Friendly staff, we waited a bit for a table.', '2020-03-17 10:52:00'),
  (90, 8, 4, 'Good flavours, slightly too spicy for me.', '2020-04-23 10:21:00'),
  (27, 18, 1, 'Very disappointing, will not order again.', '2020-04-04 19:55:00'),
  (189, 18, 4, 'Reasonable prices for this neighbourhood.', '2020-06-04 16:06:00'),
  (200, 12, 5, 'Fresh ingredients and generous portions, five stars.', '2020-04-06 19:17:00'),
  (73, 30, 5, 'Perfect evening, the main course was outstanding.', '2020-02-18 13:28:00'),
  (142, 4, 4, 'Food was good, packaging could be better.', '2020-04-05 09:56:00'),
  (157, 8, 3, 'Decent food but the order took 50 minutes.', '2020-06-03 22:49:00'),
  (117, 29, 4, 'Arrived on time, one side dish was missing but they refunded it.', '2020-06-24 22:02:00'),
  (91, 3, 5, 'The vegan options are the best in the area.', '2020-06-14 14:40:00'),
  (190, 22, 4, 'Nice atmosphere, the starter could be bigger.', '2020-04-18 08:54:00'),
  (43, 24, 3, 'Portions got smaller since my last visit.', '2020-06-12 14:24:00'),
  (50, 24, 4, 'Good flavours, slightly too spicy for me.', '2020-05-14 12:42:00'),
  (101, 3, 5, 'Lovely place for a family dinner, the kids loved it.', '2020-01-27 20:26:00'),
  (98, 19, 5, 'Always reliable, this is our Friday night place.', '2020-06-01 11:33:00'),
  (152, 13, 4, 'Good meal overall, would come back.', '2020-05-06 18:21:00'),
  (7, 19, 5, 'Fast service and the dessert was amazing.', '2020-02-24 17:27:00'),
  (110, 23, 2, 'Order took almost an hour and the food was cold.', '2020-04-08 08:39:00'),
  (39, 20, 5, 'Beautiful presentation and the taste matched it.', '2020-01-05 10:35:00'),
  (192, 10, 5, 'Best meal I had this month, will order again.', '2020-05-02 15:11:00'),
  (133, 27, 2, 'Table was not ready even though we booked.', '2020-05-17 22:40:00'),
  (83, 19, 3, 'Average experience, nothing special.', '2020-01-30 17:04:00'),
  (104, 10, 4, 'Very good food, delivery was a little slow.', '2020-04-30 21:40:00'),
  (81, 19, 4, 'Reasonable prices for this neighbourhood.', '2020-05-28 13:25:00'),
  (120, 21, 4, 'Food was good, packaging could be better.', '2020-05-27 18:16:00');

-- ---------------------------------------------------------------------
-- 9) UPDATE - normal day-to-day changes
-- ---------------------------------------------------------------------
-- 9a) The courier confirmed delivery of order 7567, which was still
--     'Out for Delivery' when it was first recorded.
UPDATE delivery_orders
   SET delivery_status = 'Delivered',
       delivered_at    = '2020-02-08 20:45:00'
 WHERE order_id = 7567
   AND delivery_status = 'Out for Delivery';

-- 9b) End of the data period (1 July 2020): retire every coupon whose
--     validity has already ended.
UPDATE promotion_coupons
   SET is_active = 0
 WHERE valid_until < '2020-07-01';

-- 9c) Fix the dining-room payment method that was keyed in wrongly:
--     the guest of order 15539 paid with a debit card, not a credit card.

UPDATE payments
   SET payment_method = 'Debit Card'
 WHERE order_id = 15539
   AND payment_method = 'Credit Card';

-- ---------------------------------------------------------------------
-- 10) DELETE
-- ---------------------------------------------------------------------
-- 10a) Remove the duplicate review (member 120 pressed "submit" twice,
--      one minute apart, with the same rating and text). Keep the first one.
DELETE FROM reviews
 WHERE member_id = 120
   AND restaurant_id = 21
   AND created_at = '2020-05-27 18:16:00';

-- 10b) Remove retired coupons that were never used by any order
--      (the PASSOVER18 campaign got no orders). Coupons that were used
--      must stay, because orders.coupon_id still references them.
DELETE FROM promotion_coupons
 WHERE is_active = 0
   AND coupon_id NOT IN (SELECT coupon_id FROM (
         SELECT DISTINCT coupon_id FROM orders WHERE coupon_id IS NOT NULL) AS used_coupons);

-- End of DML

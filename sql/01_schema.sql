-- =====================================================================
-- File   : 01_schema.sql
-- Purpose: Data Definition Language - builds the whole schema
--          (14 tables, primary/unique/check constraints, foreign keys,
--          indexes, and six business-rule triggers).
-- Target : MySQL 8.4 LTS (also runs on MySQL 8.0)
-- Order  : 1) DROP + CREATE DATABASE
--          2) CREATE TABLE (masters first, then transactions)
--          3) ALTER TABLE ... ADD FOREIGN KEY (all 17 FKs)
--          4) ALTER TABLE ... ADD INDEX / DROP INDEX
--          5) CREATE TRIGGER (6 triggers: INSERT and UPDATE rules)
-- The script is idempotent: running it again rebuilds an empty schema.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1) DROP and CREATE the database
-- ---------------------------------------------------------------------
DROP DATABASE IF EXISTS food_ordering;
CREATE DATABASE food_ordering
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_0900_ai_ci;
USE food_ordering;

-- Defensive drops (children first) so the table section can also be
-- run on its own inside an existing database.
DROP TABLE IF EXISTS delivery_orders;
DROP TABLE IF EXISTS dine_in_orders;
DROP TABLE IF EXISTS reviews;
DROP TABLE IF EXISTS payments;
DROP TABLE IF EXISTS order_details;
DROP TABLE IF EXISTS orders;
DROP TABLE IF EXISTS promotion_coupons;
DROP TABLE IF EXISTS meals;
DROP TABLE IF EXISTS members;
DROP TABLE IF EXISTS restaurants;
DROP TABLE IF EXISTS restaurant_types;
DROP TABLE IF EXISTS meal_types;
DROP TABLE IF EXISTS serve_types;
DROP TABLE IF EXISTS cities;

-- ---------------------------------------------------------------------
-- 2) CREATE TABLE - master tables
-- ---------------------------------------------------------------------

-- cities (Kaggle cities.csv - restored as a master table after
CREATE TABLE cities (
  city_id    TINYINT UNSIGNED NOT NULL,
  city_name  VARCHAR(40)      NOT NULL,
  CONSTRAINT pk_cities     PRIMARY KEY (city_id),
  CONSTRAINT uq_city_name  UNIQUE (city_name)
) ENGINE = InnoDB;

-- serve_types (Kaggle serve_types.csv) - the course of a meal
CREATE TABLE serve_types (
  serve_type_id  TINYINT UNSIGNED NOT NULL,
  serve_type     VARCHAR(20)      NOT NULL,
  CONSTRAINT pk_serve_types  PRIMARY KEY (serve_type_id),
  CONSTRAINT uq_serve_type   UNIQUE (serve_type),
  CONSTRAINT ck_serve_type   CHECK (serve_type IN
    ('Starter','Main','Dessert','Side','Soup','Salad','Drink','Snack','Breakfast','Kids Menu'))
) ENGINE = InnoDB;

-- meal_types (Kaggle meal_types.csv) - main ingredient category
CREATE TABLE meal_types (
  meal_type_id  TINYINT UNSIGNED NOT NULL,
  meal_type     VARCHAR(20)      NOT NULL,
  CONSTRAINT pk_meal_types  PRIMARY KEY (meal_type_id),
  CONSTRAINT uq_meal_type   UNIQUE (meal_type)
) ENGINE = InnoDB;

-- restaurant_types (Kaggle restaurant_types.csv) - cuisine / style
CREATE TABLE restaurant_types (
  restaurant_type_id  TINYINT UNSIGNED NOT NULL,
  restaurant_type     VARCHAR(30)      NOT NULL,
  CONSTRAINT pk_restaurant_types  PRIMARY KEY (restaurant_type_id),
  CONSTRAINT uq_restaurant_type   UNIQUE (restaurant_type)
) ENGINE = InnoDB;

-- restaurants (Kaggle restaurants.csv)
CREATE TABLE restaurants (
  restaurant_id       SMALLINT UNSIGNED NOT NULL,
  restaurant_name     VARCHAR(60)       NOT NULL,
  restaurant_type_id  TINYINT UNSIGNED  NOT NULL,
  income_percentage   DECIMAL(4,3)      NOT NULL,
  city_id             TINYINT UNSIGNED  NOT NULL,
  CONSTRAINT pk_restaurants        PRIMARY KEY (restaurant_id),
  CONSTRAINT uq_restaurant_name    UNIQUE (restaurant_name),
  CONSTRAINT ck_income_pct         CHECK (income_percentage BETWEEN 0 AND 1)
) ENGINE = InnoDB;

-- members (Kaggle members.csv)
CREATE TABLE members (
  member_id       SMALLINT UNSIGNED NOT NULL,
  first_name      VARCHAR(40)       NOT NULL,
  surname         VARCHAR(40)       NOT NULL,
  sex             CHAR(1)           NOT NULL,
  email           VARCHAR(100)      NOT NULL,
  monthly_budget  DECIMAL(7,2)      NOT NULL,
  city_id         TINYINT UNSIGNED  NOT NULL,
  CONSTRAINT pk_members         PRIMARY KEY (member_id),
  CONSTRAINT uq_member_email    UNIQUE (email),
  CONSTRAINT ck_member_sex      CHECK (sex IN ('M','F')),
  CONSTRAINT ck_member_budget   CHECK (monthly_budget IN (500, 600, 800, 1000))
) ENGINE = InnoDB;

-- meals (Kaggle meals.csv) - price here is the CURRENT menu price
-- and is the single source of truth for "price today".
CREATE TABLE meals (
  meal_id        SMALLINT UNSIGNED NOT NULL,
  restaurant_id  SMALLINT UNSIGNED NOT NULL,
  serve_type_id  TINYINT UNSIGNED  NOT NULL,
  meal_type_id   TINYINT UNSIGNED  NOT NULL,
  hot_cold       VARCHAR(4)        NOT NULL,
  meal_name      VARCHAR(60)       NOT NULL,
  price          DECIMAL(6,2)      NOT NULL,
  CONSTRAINT pk_meals                     PRIMARY KEY (meal_id),
  CONSTRAINT uq_meal_name_per_restaurant  UNIQUE (restaurant_id, meal_name),
  CONSTRAINT ck_meal_hot_cold             CHECK (hot_cold IN ('Hot','Cold')),
  CONSTRAINT ck_meal_price                CHECK (price >= 0)
) ENGINE = InnoDB;

-- promotion_coupons (created entity) - discount codes
CREATE TABLE promotion_coupons (
  coupon_id            SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
  coupon_code          VARCHAR(20)       NOT NULL,
  discount_percentage  DECIMAL(4,3)      NOT NULL,
  minimum_amount       DECIMAL(8,2)      NOT NULL DEFAULT 0,
  valid_from           DATE              NOT NULL,
  valid_until          DATE              NOT NULL,
  is_active            TINYINT(1)        NOT NULL DEFAULT 1,
  CONSTRAINT pk_promotion_coupons  PRIMARY KEY (coupon_id),
  CONSTRAINT uq_coupon_code        UNIQUE (coupon_code),
  CONSTRAINT ck_coupon_discount    CHECK (discount_percentage > 0 AND discount_percentage <= 1),
  CONSTRAINT ck_coupon_min         CHECK (minimum_amount >= 0),
  CONSTRAINT ck_coupon_dates       CHECK (valid_until >= valid_from),
  CONSTRAINT ck_coupon_active      CHECK (is_active IN (0, 1))
) ENGINE = InnoDB;

-- ---------------------------------------------------------------------
-- 2) CREATE TABLE - transaction tables
-- ---------------------------------------------------------------------

-- orders (Kaggle orders.csv) - SUPERTYPE of the partial, disjoint
-- specialization {dine_in_orders, delivery_orders}.
-- service_type is the discriminator (NULL = not recorded).
CREATE TABLE orders (
  order_id       INT UNSIGNED      NOT NULL,
  order_date     DATE              NOT NULL,
  order_time     TIME              NOT NULL,
  member_id      SMALLINT UNSIGNED NOT NULL,
  restaurant_id  SMALLINT UNSIGNED NOT NULL,
  total_order    DECIMAL(8,2)      NOT NULL,
  coupon_id      SMALLINT UNSIGNED NULL,
  service_type   VARCHAR(8)        NULL,
  CONSTRAINT pk_orders                  PRIMARY KEY (order_id),
  -- lets each subtype reference (order_id, service_type) so a
  -- Dine-in order can never also appear as a Delivery order
  CONSTRAINT uq_order_id_service        UNIQUE (order_id, service_type),
  -- business rule: a member may use each coupon only once
  CONSTRAINT uq_coupon_once_per_member  UNIQUE (coupon_id, member_id),
  CONSTRAINT ck_order_total             CHECK (total_order >= 0),
  CONSTRAINT ck_order_service           CHECK (service_type IS NULL OR service_type IN ('Dine-in','Delivery'))
) ENGINE = InnoDB;

-- order_details (Kaggle order_details.csv) - WEAK entity owned by
-- orders. Identified by (order_id, line_no). Repeated meals in the
-- same order are stored once with a quantity.
CREATE TABLE order_details (
  order_id             INT UNSIGNED      NOT NULL,
  line_no              SMALLINT UNSIGNED NOT NULL,
  meal_id              SMALLINT UNSIGNED NOT NULL,
  quantity             SMALLINT UNSIGNED NOT NULL,
  unit_price_at_order  DECIMAL(6,2)      NOT NULL,
  line_total           DECIMAL(9,2) AS (quantity * unit_price_at_order) VIRTUAL,
  CONSTRAINT pk_order_details  PRIMARY KEY (order_id, line_no),
  CONSTRAINT uq_order_meal     UNIQUE (order_id, meal_id),
  CONSTRAINT ck_od_quantity    CHECK (quantity > 0),
  CONSTRAINT ck_od_price       CHECK (unit_price_at_order >= 0)
) ENGINE = InnoDB;

-- payments (created entity) - at most one payment per order (1:1)
CREATE TABLE payments (
  payment_id             INT UNSIGNED  NOT NULL AUTO_INCREMENT,
  order_id               INT UNSIGNED  NOT NULL,
  paid_at                DATETIME      NOT NULL,
  amount                 DECIMAL(8,2)  NOT NULL,
  payment_method         VARCHAR(20)   NOT NULL,
  transaction_reference  VARCHAR(30)   NULL,
  CONSTRAINT pk_payments         PRIMARY KEY (payment_id),
  CONSTRAINT uq_payment_order    UNIQUE (order_id),
  CONSTRAINT uq_payment_txn      UNIQUE (transaction_reference),
  CONSTRAINT ck_payment_amount   CHECK (amount >= 0),
  CONSTRAINT ck_payment_method   CHECK (payment_method IN ('Cash','Credit Card','Debit Card','Mobile Wallet')),
  CONSTRAINT ck_payment_txn      CHECK ((payment_method = 'Cash' AND transaction_reference IS NULL)
                                     OR (payment_method <> 'Cash' AND transaction_reference IS NOT NULL))
) ENGINE = InnoDB;

-- reviews (created entity) - a member rates a restaurant
CREATE TABLE reviews (
  review_id      INT UNSIGNED      NOT NULL AUTO_INCREMENT,
  member_id      SMALLINT UNSIGNED NOT NULL,
  restaurant_id  SMALLINT UNSIGNED NOT NULL,
  rating         TINYINT UNSIGNED  NOT NULL,
  review_text    VARCHAR(500)      NULL,
  created_at     DATETIME          NOT NULL,
  CONSTRAINT pk_reviews                        PRIMARY KEY (review_id),
  CONSTRAINT uq_review_member_restaurant_time  UNIQUE (member_id, restaurant_id, created_at),
  CONSTRAINT ck_review_rating                  CHECK (rating BETWEEN 1 AND 5)
) ENGINE = InnoDB;

-- dine_in_orders (created entity) - SUBTYPE of orders (PK = FK)
CREATE TABLE dine_in_orders (
  order_id      INT UNSIGNED      NOT NULL,
  service_type  VARCHAR(8)        NOT NULL DEFAULT 'Dine-in',
  guest_count   TINYINT UNSIGNED  NOT NULL,
  table_number  SMALLINT UNSIGNED NOT NULL,
  seated_at     DATETIME          NOT NULL,
  closed_at     DATETIME          NULL,
  CONSTRAINT pk_dine_in_orders  PRIMARY KEY (order_id),
  CONSTRAINT ck_dine_in_type    CHECK (service_type = 'Dine-in'),
  CONSTRAINT ck_dine_in_guests  CHECK (guest_count BETWEEN 1 AND 20),
  CONSTRAINT ck_dine_in_table   CHECK (table_number >= 1),
  CONSTRAINT ck_dine_in_times   CHECK (closed_at IS NULL OR closed_at >= seated_at)
) ENGINE = InnoDB;

-- delivery_orders (created entity) - SUBTYPE of orders (PK = FK)
CREATE TABLE delivery_orders (
  order_id               INT UNSIGNED  NOT NULL,
  service_type           VARCHAR(8)    NOT NULL DEFAULT 'Delivery',
  recipient_name         VARCHAR(80)   NOT NULL,
  recipient_phone        VARCHAR(20)   NOT NULL,
  street_address         VARCHAR(100)  NOT NULL,
  city_id                TINYINT UNSIGNED NOT NULL,
  delivery_status        VARCHAR(20)   NOT NULL DEFAULT 'Preparing',
  dispatched_at          DATETIME      NULL,
  delivered_at           DATETIME      NULL,
  delivery_instructions  VARCHAR(200)  NULL,
  CONSTRAINT pk_delivery_orders  PRIMARY KEY (order_id),
  CONSTRAINT ck_delivery_type    CHECK (service_type = 'Delivery'),
  CONSTRAINT ck_delivery_status  CHECK (delivery_status IN ('Preparing','Out for Delivery','Delivered','Cancelled')),
  -- a delivery can only be delivered after it was dispatched
  CONSTRAINT ck_delivery_times   CHECK (delivered_at IS NULL
                                     OR (dispatched_at IS NOT NULL AND delivered_at >= dispatched_at)),
  -- the status must agree with the timestamps that are filled in
  CONSTRAINT ck_delivery_status_times CHECK (
       (delivery_status = 'Preparing'        AND dispatched_at IS NULL     AND delivered_at IS NULL)
    OR (delivery_status = 'Out for Delivery' AND dispatched_at IS NOT NULL AND delivered_at IS NULL)
    OR (delivery_status = 'Delivered'        AND dispatched_at IS NOT NULL AND delivered_at IS NOT NULL)
    OR (delivery_status = 'Cancelled'        AND delivered_at IS NULL))
) ENGINE = InnoDB;

-- ---------------------------------------------------------------------
-- 3) ALTER TABLE - foreign keys (17 in total)
--    Master rows are protected with ON DELETE RESTRICT; the weak entity
--    order_details is deleted together with its owner (CASCADE).
-- ---------------------------------------------------------------------
ALTER TABLE restaurants
  ADD CONSTRAINT fk_restaurants_type FOREIGN KEY (restaurant_type_id)
      REFERENCES restaurant_types (restaurant_type_id) ON UPDATE CASCADE ON DELETE RESTRICT,
  ADD CONSTRAINT fk_restaurants_city FOREIGN KEY (city_id)
      REFERENCES cities (city_id) ON UPDATE CASCADE ON DELETE RESTRICT;

ALTER TABLE members
  ADD CONSTRAINT fk_members_city FOREIGN KEY (city_id)
      REFERENCES cities (city_id) ON UPDATE CASCADE ON DELETE RESTRICT;

ALTER TABLE meals
  ADD CONSTRAINT fk_meals_restaurant FOREIGN KEY (restaurant_id)
      REFERENCES restaurants (restaurant_id) ON UPDATE CASCADE ON DELETE RESTRICT,
  ADD CONSTRAINT fk_meals_serve_type FOREIGN KEY (serve_type_id)
      REFERENCES serve_types (serve_type_id) ON UPDATE CASCADE ON DELETE RESTRICT,
  ADD CONSTRAINT fk_meals_meal_type FOREIGN KEY (meal_type_id)
      REFERENCES meal_types (meal_type_id) ON UPDATE CASCADE ON DELETE RESTRICT;

ALTER TABLE orders
  ADD CONSTRAINT fk_orders_member FOREIGN KEY (member_id)
      REFERENCES members (member_id) ON UPDATE CASCADE ON DELETE RESTRICT,
  ADD CONSTRAINT fk_orders_restaurant FOREIGN KEY (restaurant_id)
      REFERENCES restaurants (restaurant_id) ON UPDATE CASCADE ON DELETE RESTRICT,
  ADD CONSTRAINT fk_orders_coupon FOREIGN KEY (coupon_id)
      REFERENCES promotion_coupons (coupon_id) ON UPDATE CASCADE ON DELETE RESTRICT;

ALTER TABLE order_details
  ADD CONSTRAINT fk_od_order FOREIGN KEY (order_id)
      REFERENCES orders (order_id) ON UPDATE CASCADE ON DELETE CASCADE,
  ADD CONSTRAINT fk_od_meal FOREIGN KEY (meal_id)
      REFERENCES meals (meal_id) ON UPDATE CASCADE ON DELETE RESTRICT;

ALTER TABLE payments
  ADD CONSTRAINT fk_payments_order FOREIGN KEY (order_id)
      REFERENCES orders (order_id) ON UPDATE CASCADE ON DELETE RESTRICT;

ALTER TABLE reviews
  ADD CONSTRAINT fk_reviews_member FOREIGN KEY (member_id)
      REFERENCES members (member_id) ON UPDATE CASCADE ON DELETE CASCADE,
  ADD CONSTRAINT fk_reviews_restaurant FOREIGN KEY (restaurant_id)
      REFERENCES restaurants (restaurant_id) ON UPDATE CASCADE ON DELETE CASCADE;

-- Composite FKs enforce the disjoint specialization: a subtype row can
-- only point at an order whose discriminator has the matching value.
ALTER TABLE dine_in_orders
  ADD CONSTRAINT fk_dine_in_order FOREIGN KEY (order_id, service_type)
      REFERENCES orders (order_id, service_type) ON UPDATE RESTRICT ON DELETE RESTRICT;

ALTER TABLE delivery_orders
  ADD CONSTRAINT fk_delivery_order FOREIGN KEY (order_id, service_type)
      REFERENCES orders (order_id, service_type) ON UPDATE RESTRICT ON DELETE RESTRICT,
  -- the city of the delivery address (the street is kept per order, the
  -- city name is stored only once, in cities)
  ADD CONSTRAINT fk_delivery_city FOREIGN KEY (city_id)
      REFERENCES cities (city_id) ON UPDATE CASCADE ON DELETE RESTRICT;

-- ---------------------------------------------------------------------
-- 4) ALTER TABLE - indexes for the most common query paths
-- ---------------------------------------------------------------------
ALTER TABLE orders
  ADD INDEX idx_orders_date (order_date),
  ADD INDEX idx_orders_restaurant_date (restaurant_id, order_date);

ALTER TABLE reviews
  ADD INDEX idx_reviews_restaurant (restaurant_id, rating);

-- DROP demonstration: a temporary index that turned out not to be
-- useful (hot_cold has only two values, so the index is not selective).
ALTER TABLE meals ADD INDEX idx_meals_hot_cold (hot_cold);
DROP INDEX idx_meals_hot_cold ON meals;

-- ---------------------------------------------------------------------
-- 5) Triggers - business rules that a CHECK constraint cannot express
--    (CHECK cannot look at other tables). Each rule is checked on
--    INSERT and on UPDATE, and the parent tables are protected too, so
--    a later change cannot break a rule that was true when the row
--    was inserted.
-- ---------------------------------------------------------------------
DROP TRIGGER IF EXISTS trg_od_same_restaurant;
DROP TRIGGER IF EXISTS trg_od_same_restaurant_upd;
DROP TRIGGER IF EXISTS trg_orders_restaurant_locked;
DROP TRIGGER IF EXISTS trg_meals_restaurant_locked;
DROP TRIGGER IF EXISTS trg_review_has_order;
DROP TRIGGER IF EXISTS trg_review_has_order_upd;

DELIMITER $$

-- Rule 1: a meal on an order line must belong to the same restaurant
-- that received the order.
CREATE TRIGGER trg_od_same_restaurant
BEFORE INSERT ON order_details
FOR EACH ROW
BEGIN
  IF (SELECT m.restaurant_id FROM meals m WHERE m.meal_id = NEW.meal_id)
     <> (SELECT o.restaurant_id FROM orders o WHERE o.order_id = NEW.order_id) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Meal does not belong to the restaurant of this order';
  END IF;
END$$

-- Rule 1 again when an order line is changed (other meal or other order)
CREATE TRIGGER trg_od_same_restaurant_upd
BEFORE UPDATE ON order_details
FOR EACH ROW
BEGIN
  IF (NEW.meal_id <> OLD.meal_id OR NEW.order_id <> OLD.order_id)
     AND (SELECT m.restaurant_id FROM meals m WHERE m.meal_id = NEW.meal_id)
         <> (SELECT o.restaurant_id FROM orders o WHERE o.order_id = NEW.order_id) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Meal does not belong to the restaurant of this order';
  END IF;
END$$

-- Rule 1 from the parent side: an order that already has meal lines
-- cannot be moved to another restaurant.
CREATE TRIGGER trg_orders_restaurant_locked
BEFORE UPDATE ON orders
FOR EACH ROW
BEGIN
  IF NEW.restaurant_id <> OLD.restaurant_id
     AND EXISTS (SELECT 1 FROM order_details d WHERE d.order_id = OLD.order_id) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Order already has meal lines; its restaurant cannot change';
  END IF;
END$$

-- Rule 1 from the parent side: a meal that already appears on order
-- lines cannot be moved to another restaurant.
CREATE TRIGGER trg_meals_restaurant_locked
BEFORE UPDATE ON meals
FOR EACH ROW
BEGIN
  IF NEW.restaurant_id <> OLD.restaurant_id
     AND EXISTS (SELECT 1 FROM order_details d WHERE d.meal_id = OLD.meal_id) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Meal has already been ordered; its restaurant cannot change';
  END IF;
END$$

-- Rule 2: a member can only review a restaurant where they had a
-- completed order (an order with at least one meal line) placed
-- BEFORE the review was written.
CREATE TRIGGER trg_review_has_order
BEFORE INSERT ON reviews
FOR EACH ROW
BEGIN
  IF NOT EXISTS (
      SELECT 1
      FROM orders o
      JOIN order_details d ON d.order_id = o.order_id
      WHERE o.member_id = NEW.member_id
        AND o.restaurant_id = NEW.restaurant_id
        AND TIMESTAMP(o.order_date, o.order_time) < NEW.created_at) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Reviewer has no earlier completed order at this restaurant';
  END IF;
END$$

-- Rule 2 again when a review is changed (other member, restaurant or time)
CREATE TRIGGER trg_review_has_order_upd
BEFORE UPDATE ON reviews
FOR EACH ROW
BEGIN
  IF (NEW.member_id <> OLD.member_id OR NEW.restaurant_id <> OLD.restaurant_id
      OR NEW.created_at <> OLD.created_at)
     AND NOT EXISTS (
      SELECT 1
      FROM orders o
      JOIN order_details d ON d.order_id = o.order_id
      WHERE o.member_id = NEW.member_id
        AND o.restaurant_id = NEW.restaurant_id
        AND TIMESTAMP(o.order_date, o.order_time) < NEW.created_at) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Reviewer has no earlier completed order at this restaurant';
  END IF;
END$$

DELIMITER ;

-- End of DDL

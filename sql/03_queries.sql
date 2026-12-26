-- =====================================================================
-- File   : 03_queries.sql
-- Purpose: 18 business queries 
--          9 basic queries (1-2 tables, all use aggregation, no subqueries)
--          9 advanced queries (2+ tables: JOINs, subqueries in FROM,
--          correlated subqueries, UNION ALL, INTERSECT, window functions)
-- Terms  : non-empty order = an order with at least one meal line.
--          Empty orders (no meal lines, total_order = 0) are assumed to
--          be abandoned; the Kaggle data has no order-status column.
--          Order value = total_order, the subtotal before any coupon.
--          Payments exist only for the sample of orders in `payments`.
--          Amounts are in Israeli shekels (ILS).
-- Target : MySQL 8.4 (INTERSECT needs MySQL 8.0.31 or newer)
-- =====================================================================
USE food_ordering;

-- ---------------------------------------------------------------------
-- Query 01  : Monthly Order Volume and Order Value
-- Type      : Basic query
-- SQL used  : aggregation (COUNT, SUM, AVG), DATE_FORMAT, BETWEEN, GROUP BY
-- Objective : Shows how many non-empty orders (orders with at least
--              one meal line) the platform handled in each month of
--              January-June 2020, their total order value and the
--              average order value, so management can see the sales
--              trend over the half year. Order value is the order
--              total before any coupon; payments are recorded only
--              for a sample of orders, so this is not cash received.
-- ---------------------------------------------------------------------
SELECT DATE_FORMAT(order_date, '%Y-%m')  AS order_month,
       COUNT(*)                         AS nonempty_orders,
       ROUND(SUM(total_order), 2)       AS gross_order_value_ils,
       ROUND(AVG(total_order), 2)       AS avg_order_value
FROM orders
WHERE total_order > 0
  AND order_date BETWEEN '2020-01-01' AND '2020-06-30'
GROUP BY order_month
ORDER BY order_month;

-- ---------------------------------------------------------------------
-- Query 02  : Peak Ordering Hours
-- Type      : Basic query
-- SQL used  : aggregation (COUNT, SUM; SUM() OVER () is the built-in SUM aggregate used for the % share), HOUR(), derived attribute, GROUP BY
-- Objective : Finds which hours of the day get the most non-empty
--              orders and order value, so restaurants know when to
--              schedule more kitchen staff and couriers. Empty orders
--              are excluded, as in Q1 and Q10.
-- ---------------------------------------------------------------------
SELECT HOUR(order_time)                AS order_hour,
       COUNT(*)                        AS nonempty_orders,
       ROUND(SUM(total_order), 2)      AS gross_order_value_ils,
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_of_nonempty_orders
FROM orders
WHERE total_order > 0
GROUP BY order_hour
ORDER BY nonempty_orders DESC;

-- ---------------------------------------------------------------------
-- Query 03  : Members Whose Spending Grew the Most (January vs June)
-- Type      : Advanced query
-- SQL used  : JOIN (members, orders, cities), conditional aggregation (SUM + CASE), derived attributes, HAVING
-- Objective : Compares each member's order value in January 2020
--              with June 2020 and lists the 10 members whose spending
--              grew the most. These growing customers are good
--              targets for a loyalty offer; the same query sorted the
--              other way finds customers who are slipping away.
-- ---------------------------------------------------------------------
SELECT m.member_id,
       CONCAT(m.first_name, ' ', m.surname)  AS member_name,
       c.city_name,
       ROUND(SUM(CASE WHEN MONTH(o.order_date) = 1 THEN o.total_order ELSE 0 END), 2) AS jan_value_ils,
       ROUND(SUM(CASE WHEN MONTH(o.order_date) = 6 THEN o.total_order ELSE 0 END), 2) AS jun_value_ils,
       ROUND(SUM(CASE WHEN MONTH(o.order_date) = 6 THEN o.total_order ELSE 0 END)
           - SUM(CASE WHEN MONTH(o.order_date) = 1 THEN o.total_order ELSE 0 END), 2) AS growth_ils,
       ROUND(100 * (SUM(CASE WHEN MONTH(o.order_date) = 6 THEN o.total_order ELSE 0 END)
                  / SUM(CASE WHEN MONTH(o.order_date) = 1 THEN o.total_order ELSE 0 END) - 1), 1) AS growth_pct
FROM members m
JOIN orders o ON o.member_id = m.member_id
JOIN cities c ON c.city_id   = m.city_id
WHERE o.order_date BETWEEN '2020-01-01' AND '2020-06-30'
GROUP BY m.member_id, member_name, c.city_name
HAVING jan_value_ils > 0
ORDER BY growth_ils DESC
LIMIT 10;

-- ---------------------------------------------------------------------
-- Query 04  : Empty-Order Rate at the Busiest Restaurants
-- Type      : Basic query
-- SQL used  : aggregation (COUNT, SUM; SUM() OVER () is the built-in SUM aggregate used for the group rate), CASE, derived attributes, GROUP BY, HAVING
-- Objective : An empty order has no meal lines and a total of 0. The
--              data has no status column, so we assume these orders
--              were started but abandoned. HAVING keeps only the
--              busiest restaurants, with at least 1,200 orders (10 of
--              the 30), because a problem at a high-volume restaurant
--              loses the most sales. For each of them the query shows
--              the empty-order rate and compares it with the rate of
--              the whole group (group_rate_pct). The window total is
--              computed after HAVING, so it covers only these 10
--              restaurants. A rate clearly above the group rate may
--              point to problems with that restaurant's menu or
--              ordering page.
-- ---------------------------------------------------------------------
SELECT restaurant_id,
       COUNT(*)                                          AS all_orders,
       SUM(CASE WHEN total_order = 0 THEN 1 ELSE 0 END)  AS orders_without_items,
       ROUND(100 * SUM(CASE WHEN total_order = 0 THEN 1 ELSE 0 END) / COUNT(*), 2) AS empty_rate_pct,
       ROUND(100 * SUM(SUM(CASE WHEN total_order = 0 THEN 1 ELSE 0 END)) OVER ()
                 / SUM(COUNT(*)) OVER (), 2)             AS group_rate_pct
FROM orders
GROUP BY restaurant_id
HAVING all_orders >= 1200
ORDER BY empty_rate_pct DESC, restaurant_id;

-- ---------------------------------------------------------------------
-- Query 05  : Members by E-mail Provider
-- Type      : Basic query
-- SQL used  : aggregation (COUNT, AVG), SUBSTRING_INDEX, LIKE, derived attribute, GROUP BY
-- Objective : Groups members by e-mail provider and shows how many
--              use a local Israeli provider (.co.il) and their
--              average budget. The marketing team uses this to plan
--              e-mail campaigns and check deliverability per
--              provider.
-- ---------------------------------------------------------------------
SELECT SUBSTRING_INDEX(email, '@', -1)              AS email_domain,
       CASE WHEN email LIKE '%.co.il' THEN 'Israeli' ELSE 'International' END AS provider_type,
       COUNT(*)                                     AS members,
       ROUND(AVG(monthly_budget), 2)                AS avg_budget
FROM members
GROUP BY email_domain, provider_type
ORDER BY members DESC;

-- ---------------------------------------------------------------------
-- Query 06  : Order Value and Platform Commission by Cuisine and City
-- Type      : Advanced query
-- SQL used  : JOIN (orders, restaurants, restaurant_types, cities), aggregation, derived attribute
-- Objective : Calculates the order value of each cuisine type in
--              each city and how much commission the platform earns
--              (order value x income_percentage). Shows management
--              which cuisine/city combinations bring in the most
--              income.
-- ---------------------------------------------------------------------
SELECT rt.restaurant_type,
       c.city_name,
       COUNT(DISTINCT r.restaurant_id)                    AS restaurants,
       COUNT(o.order_id)                                  AS orders,
       ROUND(SUM(o.total_order), 2)                       AS gross_order_value_ils,
       ROUND(SUM(o.total_order * r.income_percentage), 2) AS platform_commission_ils
FROM orders o
JOIN restaurants      r  ON r.restaurant_id       = o.restaurant_id
JOIN restaurant_types rt ON rt.restaurant_type_id = r.restaurant_type_id
JOIN cities           c  ON c.city_id             = r.city_id
GROUP BY rt.restaurant_type, c.city_name
ORDER BY platform_commission_ils DESC
LIMIT 12;

-- ---------------------------------------------------------------------
-- Query 07  : Menu Price Profile by Course and Temperature
-- Type      : Basic query
-- SQL used  : JOIN of 2 tables, aggregation (COUNT, MIN, MAX, AVG), IN, GROUP BY
-- Objective : Summarises the menu: for each course (Starter, Main,
--              Dessert) and hot/cold option it shows how many meals
--              exist and their cheapest, most expensive and average
--              price. Restaurants use it to check that their prices
--              are in line with the platform.
-- ---------------------------------------------------------------------
SELECT s.serve_type AS course,
       m.hot_cold,
       COUNT(*)              AS meals_on_menu,
       MIN(m.price)            AS cheapest,
       MAX(m.price)            AS most_expensive,
       ROUND(AVG(m.price), 2)  AS avg_price
FROM meals m
JOIN serve_types s ON s.serve_type_id = m.serve_type_id
WHERE s.serve_type IN ('Starter', 'Main', 'Dessert')
GROUP BY s.serve_type_id, s.serve_type, m.hot_cold
ORDER BY s.serve_type_id, m.hot_cold;

-- ---------------------------------------------------------------------
-- Query 08  : Top 10 Best-Selling Meals
-- Type      : Basic query
-- SQL used  : aggregation (SUM, COUNT), GROUP BY, ORDER BY, LIMIT
-- Objective : Ranks meals by the number of portions sold and the
--              order value they generated, so restaurants know which
--              dishes to promote and always keep in stock. (Meal
--              names in the Kaggle data are anonymised, so the
--              meal_id identifies the dish.)
-- ---------------------------------------------------------------------
SELECT meal_id,
       SUM(quantity)              AS portions_sold,
       COUNT(DISTINCT order_id)   AS orders_containing,
       ROUND(SUM(line_total), 2)  AS meal_order_value_ils
FROM order_details
GROUP BY meal_id
ORDER BY portions_sold DESC
LIMIT 10;

-- ---------------------------------------------------------------------
-- Query 09  : Premium Dish Sales in Each Restaurant (Correlated Subquery)
-- Type      : Advanced query
-- SQL used  : JOIN, correlated subquery, aggregation, derived table
-- Objective : For every restaurant, finds its most expensive
--              (premium) dish using a correlated subquery and shows
--              how many portions of it were sold and their value at
--              today's price. The 15 premium dishes that sold the
--              least are listed first, so restaurants can decide
--              whether their top-priced dish is worth keeping.
-- ---------------------------------------------------------------------
SELECT m.restaurant_id,
       m.meal_id,
       m.meal_name,
       m.price                     AS premium_price,
       s.portions_sold,
       ROUND(s.portions_sold * m.price, 2) AS value_at_current_price
FROM meals m
JOIN (SELECT meal_id, SUM(quantity) AS portions_sold
      FROM order_details
      GROUP BY meal_id) s ON s.meal_id = m.meal_id
WHERE m.price = (SELECT MAX(m2.price)
                 FROM meals m2
                 WHERE m2.restaurant_id = m.restaurant_id)
ORDER BY s.portions_sold ASC
LIMIT 15;

-- ---------------------------------------------------------------------
-- Query 10  : Orders by Day of the Week
-- Type      : Basic query
-- SQL used  : aggregation (COUNT, AVG, SUM), DAYNAME, DAYOFWEEK, derived attribute, GROUP BY
-- Objective : Shows how many non-empty orders each day of the week
--              gets and the average order value. In Israel the
--              weekend is Friday and Saturday, so this tells
--              restaurants whether weekend demand needs extra staff.
-- ---------------------------------------------------------------------
SELECT DAYOFWEEK(order_date)        AS day_no,
       DAYNAME(order_date)          AS day_name,
       COUNT(*)                     AS nonempty_orders,
       ROUND(AVG(total_order), 2)   AS avg_order_value,
       ROUND(SUM(total_order), 2)   AS gross_order_value_ils
FROM orders
WHERE total_order > 0
GROUP BY day_no, day_name
ORDER BY day_no;

-- ---------------------------------------------------------------------
-- Query 11  : Coupon Campaign Effectiveness
-- Type      : Advanced query
-- SQL used  : LEFT JOIN (promotion_coupons, orders, payments), aggregation, COALESCE
-- Objective : For every coupon campaign it shows how many orders
--              used it, the order value before the discount, what the
--              customers actually paid and how much discount the
--              platform gave away. Management uses this to decide
--              which campaigns to repeat.
-- ---------------------------------------------------------------------
SELECT c.coupon_code,
       c.discount_percentage,
       c.valid_from,
       c.valid_until,
       COUNT(o.order_id)                                AS times_used,
       COALESCE(SUM(o.total_order), 0)                  AS gross_value_ils,
       COALESCE(SUM(p.amount), 0)                       AS paid_ils,
       COALESCE(SUM(o.total_order) - SUM(p.amount), 0)  AS discount_given_ils
FROM promotion_coupons c
LEFT JOIN orders   o ON o.coupon_id = c.coupon_id
LEFT JOIN payments p ON p.order_id  = o.order_id
GROUP BY c.coupon_id, c.coupon_code, c.discount_percentage, c.valid_from, c.valid_until
ORDER BY discount_given_ils DESC;

-- ---------------------------------------------------------------------
-- Query 12  : Loyal Members Who Have Never Written a Review
-- Type      : Advanced query
-- SQL used  : JOIN, NOT EXISTS (correlated subquery), aggregation, HAVING
-- Objective : Lists the 10 members with the most non-empty orders
--              who have never written a review. The customer team can
--              invite these loyal customers to leave feedback.
-- ---------------------------------------------------------------------
SELECT m.member_id,
       CONCAT(m.first_name, ' ', m.surname) AS member_name,
       m.email,
       COUNT(o.order_id)                    AS nonempty_orders
FROM members m
JOIN orders o ON o.member_id = m.member_id
WHERE o.total_order > 0
  AND NOT EXISTS (SELECT 1
                  FROM reviews r
                  WHERE r.member_id = m.member_id)
GROUP BY m.member_id, member_name, m.email
HAVING nonempty_orders >= 150
ORDER BY nonempty_orders DESC, m.member_id
LIMIT 10;

-- ---------------------------------------------------------------------
-- Query 13  : Payment Method Usage
-- Type      : Basic query
-- SQL used  : aggregation (COUNT, SUM, AVG; SUM() OVER () is the built-in SUM aggregate used for the % share), GROUP BY
-- Objective : Shows how customers pay (cash, credit card, debit
--              card, mobile wallet), the number of payments and the
--              money collected with each method, so the finance team
--              knows which payment channels matter most. Only the
--              orders in the payments table are counted.
-- ---------------------------------------------------------------------
SELECT payment_method,
       COUNT(*)                     AS payments,
       ROUND(SUM(amount), 2)        AS total_collected_ils,
       ROUND(AVG(amount), 2)        AS avg_payment,
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_of_payments
FROM payments
GROUP BY payment_method
ORDER BY total_collected_ils DESC;

-- ---------------------------------------------------------------------
-- Query 14  : Restaurant Rating Versus Order Value
-- Type      : Advanced query
-- SQL used  : JOIN (reviews, restaurants, restaurant_types), subquery in FROM, aggregation, HAVING
-- Objective : Puts each reviewed restaurant's average star rating
--              next to its total order value, to check whether
--              better-rated restaurants also sell more.
-- ---------------------------------------------------------------------
SELECT r.restaurant_id,
       r.restaurant_name,
       rt.restaurant_type,
       COUNT(v.review_id)        AS reviews,
       ROUND(AVG(v.rating), 2)   AS avg_rating,
       rev.gross_order_value_ils
FROM reviews v
JOIN restaurants r       ON r.restaurant_id       = v.restaurant_id
JOIN restaurant_types rt ON rt.restaurant_type_id = r.restaurant_type_id
JOIN (SELECT restaurant_id, ROUND(SUM(total_order), 2) AS gross_order_value_ils
      FROM orders
      GROUP BY restaurant_id) rev ON rev.restaurant_id = r.restaurant_id
GROUP BY r.restaurant_id, r.restaurant_name, rt.restaurant_type, rev.gross_order_value_ils
HAVING reviews >= 2
ORDER BY avg_rating DESC, rev.gross_order_value_ils DESC;

-- ---------------------------------------------------------------------
-- Query 15  : Dine-in Versus Delivery Comparison (UNION)
-- Type      : Advanced query
-- SQL used  : JOIN, UNION ALL (set operator), aggregation, TIMESTAMPDIFF
-- Objective : Compares the two service channels side by side: number
--              of orders, average order value, average number of meal
--              lines and average service time (dine-in: seated to
--              bill closed; delivery: dispatched to delivered).
-- ---------------------------------------------------------------------
SELECT 'Dine-in'                                   AS channel,
       COUNT(*)                                    AS orders,
       ROUND(AVG(o.total_order), 2)                AS avg_order_value,
       ROUND(AVG(l.line_count), 2)                 AS avg_meal_lines,
       ROUND(AVG(TIMESTAMPDIFF(MINUTE, d.seated_at, d.closed_at)), 1) AS avg_service_minutes
FROM dine_in_orders d
JOIN orders o ON o.order_id = d.order_id
JOIN (SELECT order_id, COUNT(*) AS line_count FROM order_details GROUP BY order_id) l
     ON l.order_id = o.order_id
UNION ALL
SELECT 'Delivery',
       COUNT(*),
       ROUND(AVG(o.total_order), 2),
       ROUND(AVG(l.line_count), 2),
       ROUND(AVG(TIMESTAMPDIFF(MINUTE, v.dispatched_at, v.delivered_at)), 1)
FROM delivery_orders v
JOIN orders o ON o.order_id = v.order_id
JOIN (SELECT order_id, COUNT(*) AS line_count FROM order_details GROUP BY order_id) l
     ON l.order_id = o.order_id
WHERE v.delivery_status = 'Delivered';

-- ---------------------------------------------------------------------
-- Query 16  : Delivery Times by City
-- Type      : Basic query
-- SQL used  : JOIN, aggregation (COUNT, AVG, MIN, MAX), TIMESTAMPDIFF, derived attribute
-- Objective : Joins each delivery to the city it was sent to and
--              shows how many deliveries went to each city and how
--              long the courier took (minutes from dispatch to
--              delivery). Operations uses this to find slow delivery
--              areas.
-- ---------------------------------------------------------------------
SELECT c.city_name                                                 AS delivery_city,
       COUNT(*)                                                     AS deliveries,
       ROUND(AVG(TIMESTAMPDIFF(MINUTE, v.dispatched_at, v.delivered_at)), 1) AS avg_minutes,
       MIN(TIMESTAMPDIFF(MINUTE, v.dispatched_at, v.delivered_at))  AS fastest,
       MAX(TIMESTAMPDIFF(MINUTE, v.dispatched_at, v.delivered_at))  AS slowest
FROM delivery_orders v
JOIN cities c ON c.city_id = v.city_id
WHERE v.delivery_status = 'Delivered'
GROUP BY c.city_name
ORDER BY avg_minutes DESC;

-- ---------------------------------------------------------------------
-- Query 17  : Retained Customers: Active in Both January and June (INTERSECT)
-- Type      : Advanced query
-- SQL used  : INTERSECT (set operator), subquery, JOIN, aggregation
-- Objective : Finds members who placed non-empty orders both in the
--              first month (January 2020) and the last full month
--              (June 2020) of the data, i.e. customers the platform
--              kept. The outer query adds their name, city and number
--              of non-empty orders from January to June.
-- ---------------------------------------------------------------------
SELECT m.member_id,
       CONCAT(m.first_name, ' ', m.surname) AS member_name,
       c.city_name,
       COUNT(o.order_id)                    AS orders_jan_to_jun
FROM members m
JOIN cities c ON c.city_id   = m.city_id
JOIN orders o ON o.member_id = m.member_id
WHERE o.total_order > 0
  AND o.order_date BETWEEN '2020-01-01' AND '2020-06-30'
  AND m.member_id IN (
        SELECT member_id FROM orders
        WHERE total_order > 0 AND order_date BETWEEN '2020-01-01' AND '2020-01-31'
        INTERSECT
        SELECT member_id FROM orders
        WHERE total_order > 0 AND order_date BETWEEN '2020-06-01' AND '2020-06-30')
GROUP BY m.member_id, member_name, c.city_name
ORDER BY orders_jan_to_jun DESC, m.member_id
LIMIT 10;

-- ---------------------------------------------------------------------
-- Query 18  : Top Two Cuisines in Each Member City
-- Type      : Advanced query
-- SQL used  : JOIN (members, cities, orders, restaurants, restaurant_types), derived table, window functions ROW_NUMBER and SUM OVER
-- Objective : For each city where members live, finds the two
--              cuisines (restaurant types) its members order from
--              most often and their share of that city's orders. This
--              helps the platform decide which kinds of restaurants
--              to recruit in each city.
-- ---------------------------------------------------------------------
SELECT city_name, rank_in_city, restaurant_type, orders, share_pct
FROM (SELECT c.city_name,
             rt.restaurant_type,
             COUNT(*) AS orders,
             ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (PARTITION BY c.city_name), 1) AS share_pct,
             ROW_NUMBER() OVER (PARTITION BY c.city_name ORDER BY COUNT(*) DESC) AS rank_in_city
      FROM members m
      JOIN cities c            ON c.city_id             = m.city_id
      JOIN orders o            ON o.member_id           = m.member_id
      JOIN restaurants r       ON r.restaurant_id       = o.restaurant_id
      JOIN restaurant_types rt ON rt.restaurant_type_id = r.restaurant_type_id
      WHERE o.total_order > 0
      GROUP BY c.city_name, rt.restaurant_type) ranked
WHERE rank_in_city <= 2
ORDER BY city_name, rank_in_city;

-- Idempotent, deterministic demo data: ~500 customers, 100 products, 20k orders, 60k items.
DO $$
BEGIN
  IF (SELECT count(*) FROM customers) = 0 THEN
    INSERT INTO customers (name, email, city)
      SELECT 'Customer ' || g, 'customer' || g || '@example.test',
             (ARRAY['London','Leeds','Sheffield','Bristol','Manchester'])[1 + g % 5]
      FROM generate_series(1, 500) g;

    INSERT INTO products (sku, name, unit_price)
      SELECT 'SKU-' || lpad(g::text, 4, '0'), 'Product ' || g,
             (5 + (g * 7) % 95) + 0.99
      FROM generate_series(1, 100) g;

    INSERT INTO orders (customer_id, status, created_at)
      SELECT 1 + (g * 37) % 500,
             (ARRAY['new','paid','shipped','cancelled'])[1 + g % 4],
             now() - (g % 365) * interval '1 day' - (g % 24) * interval '1 hour'
      FROM generate_series(1, 20000) g;

    INSERT INTO order_items (order_id, product_id, quantity, unit_price)
      SELECT o.id, p.id, 1 + (o.id + n) % 5, p.unit_price
      FROM orders o
      CROSS JOIN generate_series(1, 3) n
      JOIN products p ON p.id = 1 + ((o.id * 13 + n) % 100);

    UPDATE orders o SET total_amount = s.t
      FROM (SELECT order_id, sum(quantity * unit_price) AS t FROM order_items GROUP BY order_id) s
      WHERE s.order_id = o.id;
  END IF;
END $$;
